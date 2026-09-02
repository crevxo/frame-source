import Foundation
import AppKit
import SwiftUI

struct ReleaseUpdate: Equatable {
    let version: String
    let downloadURL: URL
}

@MainActor
final class UpdateChecker: ObservableObject {
    @Published var availableUpdate: ReleaseUpdate?
    @Published var isInstalling = false
    @Published var installError: String?
    var canInstall: (() -> Bool)?

    nonisolated private static let repoOwner = "crevxo"
    nonisolated private static let repoName = "frame"

    private var hasChecked = false

    /// Fire-and-forget: kicks off a background check and returns immediately.
    /// Never called more than once per launch, so the banner never nags twice.
    func checkOnLaunch() {
        guard !hasChecked else { return }
        hasChecked = true
        Task(priority: .background) { [weak self] in
            guard let update = await Self.fetchLatestIfNewer() else { return }
            self?.availableUpdate = update
        }
    }

    func dismiss() {
        availableUpdate = nil
    }

    func performUpdate() {
        guard let update = availableUpdate, !isInstalling else { return }
        guard canInstall?() != false else { return }
        isInstalling = true
        installError = nil
        Task(priority: .userInitiated) { [weak self] in
            do {
                try await Self.install(update)
                // On success the helper script relaunches the app and this
                // process quits, so nothing runs past install() succeeding.
            } catch {
                self?.isInstalling = false
                self?.installError = "Update failed — try again later."
            }
        }
    }

    // MARK: - Check

    private struct GitHubRelease: Decodable {
        let tag_name: String
        let assets: [Asset]
        struct Asset: Decodable {
            let name: String
            let browser_download_url: String
        }
    }

    /// Fails silently on anything — no internet, GitHub down, rate-limited, no
    /// releases yet. This is a nice-to-have and must never block app launch.
    nonisolated private static func fetchLatestIfNewer() async -> ReleaseUpdate? {
        guard let url = URL(string: "https://api.github.com/repos/\(repoOwner)/\(repoName)/releases/latest") else { return nil }
        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 8

        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, http.statusCode == 200,
              let release = try? JSONDecoder().decode(GitHubRelease.self, from: data),
              let asset = release.assets.first(where: { $0.name.caseInsensitiveCompare("Frame.zip") == .orderedSame }),
              let downloadURL = URL(string: asset.browser_download_url)
        else { return nil }

        let currentVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
        guard isNewer(release.tag_name, than: currentVersion) else { return nil }

        return ReleaseUpdate(version: release.tag_name, downloadURL: downloadURL)
    }

    /// Compares "vX.Y" style tags against a plain "X.Y" CFBundleShortVersionString.
    nonisolated static func isNewer(_ remote: String, than local: String) -> Bool {
        func components(_ s: String) -> [Int] {
            let stripped = s.first?.isLetter == true ? String(s.dropFirst()) : s
            return stripped.split(separator: ".").map { Int($0) ?? 0 }
        }
        let r = components(remote), l = components(local)
        for i in 0..<max(r.count, l.count) {
            let rv = i < r.count ? r[i] : 0
            let lv = i < l.count ? l[i] : 0
            if rv != lv { return rv > lv }
        }
        return false
    }

    // MARK: - Install

    private enum InstallError: Error {
        case badResponse, unzipFailed, malformedBundle
    }

    nonisolated private static func install(_ update: ReleaseUpdate) async throws {
        let (downloaded, response) = try await URLSession.shared.download(from: update.downloadURL)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw InstallError.badResponse
        }

        let workDir = FileManager.default.temporaryDirectory.appendingPathComponent("FrameUpdate-\(UUID().uuidString)")
        var handedOff = false
        defer {
            if !handedOff { try? FileManager.default.removeItem(at: workDir) }
        }
        let extractDir = workDir.appendingPathComponent("extracted")
        try FileManager.default.createDirectory(at: extractDir, withIntermediateDirectories: true)
        let zipPath = workDir.appendingPathComponent("update.zip")
        try FileManager.default.moveItem(at: downloaded, to: zipPath)

        let unzip = Process()
        unzip.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        unzip.arguments = ["-qq", zipPath.path, "-d", extractDir.path]
        try unzip.run()
        unzip.waitUntilExit()
        guard unzip.terminationStatus == 0 else { throw InstallError.unzipFailed }

        guard let newApp = findAppBundle(in: extractDir), isWellFormed(newApp, expectedVersion: update.version) else {
            throw InstallError.malformedBundle
        }

        let scriptPath = workDir.appendingPathComponent("swap.sh")
        try swapScript.write(to: scriptPath, atomically: true, encoding: .utf8)

        // The running binary can't overwrite itself, so a detached helper does the
        // swap after this process exits, then relaunches the new app.
        let helper = Process()
        helper.executableURL = URL(fileURLWithPath: "/bin/bash")
        helper.arguments = [
            scriptPath.path,
            newApp.path,
            Bundle.main.bundleURL.path,
            String(ProcessInfo.processInfo.processIdentifier),
            workDir.path,
        ]
        try helper.run()
        handedOff = true

        await MainActor.run {
            NSApplication.shared.terminate(nil)
        }
    }

    /// The zip may contain the .app directly or wrapped in one folder — check both.
    nonisolated private static func findAppBundle(in dir: URL) -> URL? {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { return nil }
        if let direct = items.first(where: { $0.pathExtension == "app" }) { return direct }
        for item in items {
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: item.path, isDirectory: &isDir), isDir.boolValue else { continue }
            if let nested = try? fm.contentsOfDirectory(at: item, includingPropertiesForKeys: nil),
               let found = nested.first(where: { $0.pathExtension == "app" }) {
                return found
            }
        }
        return nil
    }

    nonisolated static func isWellFormed(_ appURL: URL, expectedVersion: String) -> Bool {
        let infoPlist = appURL.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: infoPlist),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let executable = plist["CFBundleExecutable"] as? String,
              let identifier = plist["CFBundleIdentifier"] as? String,
              let version = plist["CFBundleShortVersionString"] as? String,
              plist["CFBundlePackageType"] as? String == "APPL",
              identifier == Bundle.main.bundleIdentifier,
              normalizedVersion(version) == normalizedVersion(expectedVersion)
        else { return false }
        let exePath = appURL.appendingPathComponent("Contents/MacOS/\(executable)").path
        return FileManager.default.isExecutableFile(atPath: exePath)
    }

    nonisolated private static func normalizedVersion(_ version: String) -> String {
        version.first?.isLetter == true ? String(version.dropFirst()) : version
    }

    nonisolated private static let swapScript = """
    #!/bin/bash
    set -e
    NEW_APP="$1"
    TARGET_APP="$2"
    OLD_PID="$3"
    WORK_DIR="$4"

    while kill -0 "$OLD_PID" 2>/dev/null; do
        sleep 0.2
    done

    STAGED_APP="${TARGET_APP}.new.$$"
    BACKUP_APP="${TARGET_APP}.old.$$"

    # Build the replacement beside the installed app first. If this copy fails,
    # the currently installed app is still untouched.
    rm -rf "$STAGED_APP" "$BACKUP_APP"
    cp -R "$NEW_APP" "$STAGED_APP"

    mv "$TARGET_APP" "$BACKUP_APP"
    if mv "$STAGED_APP" "$TARGET_APP"; then
        rm -rf "$BACKUP_APP"
    else
        mv "$BACKUP_APP" "$TARGET_APP"
        exit 1
    fi
    xattr -dr com.apple.quarantine "$TARGET_APP" 2>/dev/null || true
    open "$TARGET_APP"

    rm -rf "$WORK_DIR"
    rm -f "$0"
    """
}

struct UpdateBanner: View {
    @ObservedObject var updater: UpdateChecker

    var body: some View {
        if let update = updater.availableUpdate {
            HStack(spacing: 12) {
                Image(systemName: "arrow.down.circle.fill")
                    .foregroundStyle(.blue)
                Text("A new version (\(update.version)) is available.")
                    .font(.callout)
                Spacer()
                if updater.isInstalling {
                    ProgressView().controlSize(.small)
                    Text("Updating…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    if let error = updater.installError {
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                    Button("Later") { updater.dismiss() }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                    Button("Update") { updater.performUpdate() }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(.thinMaterial)
            .overlay(alignment: .bottom) { Divider() }
        }
    }
}
