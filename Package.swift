// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Frame",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Frame", targets: ["Frame"])
    ],
    dependencies: [
        .package(url: "https://github.com/chicio/ID3TagEditor.git", from: "4.0.0")
    ],
    targets: [
        .executableTarget(
            name: "Frame",
            dependencies: [
                .product(name: "ID3TagEditor", package: "ID3TagEditor")
            ],
            path: "Sources/Frame"
        ),
        .testTarget(
            name: "FrameTests",
            dependencies: ["Frame"]
        )
    ]
)
