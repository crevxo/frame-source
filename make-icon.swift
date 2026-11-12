#!/usr/bin/env swift
// Frame app icon: two stacked tags (one per file you're editing) on a blue squircle.
// Usage: swift make-icon.swift [output.png]   (defaults to ./AppIcon.png)
import AppKit
import CoreGraphics

let size = 1024
let sz = CGFloat(size)
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.png"

let cs = CGColorSpaceCreateDeviceRGB()
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                    bytesPerRow: 0, space: cs,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: r/255, green: g/255, blue: b/255, alpha: a)
}
func gradient(_ colors: [CGColor], _ locs: [CGFloat]? = nil) -> CGGradient {
    CGGradient(colorsSpace: cs, colors: colors as CFArray, locations: locs)!
}

// Continuous-corner squircle, the shape macOS uses for app icons.
func squircle(_ r: CGRect, n: CGFloat = 5) -> CGPath {
    let p = CGMutablePath()
    for i in 0...720 {
        let t = CGFloat(i) / 720 * 2 * .pi
        let c = cos(t), s = sin(t)
        let pt = CGPoint(x: r.midX + r.width/2 * pow(abs(c), 2/n) * (c < 0 ? -1 : 1),
                         y: r.midY + r.height/2 * pow(abs(s), 2/n) * (s < 0 ? -1 : 1))
        i == 0 ? p.move(to: pt) : p.addLine(to: pt)
    }
    p.closeSubpath()
    return p
}

// macOS grid: 824pt plate centered in 1024, nudged up for the drop shadow.
let plate = CGRect(x: 100, y: 112, width: 824, height: 824)
let platePath = squircle(plate)

// ── Plate ──
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 36, color: rgb(10, 20, 70, 0.45))
ctx.addPath(platePath); ctx.setFillColor(rgb(40, 70, 220)); ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(platePath); ctx.clip()
ctx.drawLinearGradient(gradient([rgb(92, 140, 255), rgb(52, 92, 240), rgb(30, 52, 196)], [0, 0.55, 1]),
                       start: CGPoint(x: plate.midX, y: plate.maxY),
                       end: CGPoint(x: plate.midX, y: plate.minY), options: [])
// Light from above: a soft glow on the top third.
ctx.drawRadialGradient(gradient([rgb(255, 255, 255, 0.30), rgb(255, 255, 255, 0)]),
                       startCenter: CGPoint(x: plate.midX, y: plate.maxY), startRadius: 0,
                       endCenter: CGPoint(x: plate.midX, y: plate.maxY), endRadius: 560, options: [])
// Rim: bright top edge, dark bottom edge, so the plate reads as a raised slab.
ctx.addPath(platePath); ctx.setLineWidth(8)
ctx.replacePathWithStrokedPath(); ctx.clip()
ctx.drawLinearGradient(gradient([rgb(255, 255, 255, 0.55), rgb(255, 255, 255, 0), rgb(0, 10, 60, 0.35)], [0, 0.5, 1]),
                       start: CGPoint(x: 0, y: plate.maxY), end: CGPoint(x: 0, y: plate.minY), options: [])
ctx.restoreGState()

// ── Tag shape (local coords, origin at body center, tip pointing left) ──
let W: CGFloat = 440, H: CGFloat = 300, tip: CGFloat = 130, R: CGFloat = 56
func tagPath(_ t: CGAffineTransform) -> CGPath {
    let p = CGMutablePath()
    let l = -W/2, r = W/2, top = H/2, bot = -H/2
    p.move(to: CGPoint(x: l + 10, y: top))
    p.addLine(to: CGPoint(x: r - R, y: top))
    p.addArc(tangent1End: CGPoint(x: r, y: top), tangent2End: CGPoint(x: r, y: top - R), radius: R)
    p.addLine(to: CGPoint(x: r, y: bot + R))
    p.addArc(tangent1End: CGPoint(x: r, y: bot), tangent2End: CGPoint(x: r - R, y: bot), radius: R)
    p.addLine(to: CGPoint(x: l + 10, y: bot))
    // Two slanted edges meeting at a softly rounded point.
    p.addArc(tangent1End: CGPoint(x: l - 6, y: bot), tangent2End: CGPoint(x: l - tip, y: 0), radius: 26)
    p.addArc(tangent1End: CGPoint(x: l - tip, y: 0), tangent2End: CGPoint(x: l - 6, y: top), radius: 30)
    p.addArc(tangent1End: CGPoint(x: l - 6, y: top), tangent2End: CGPoint(x: l + 10, y: top), radius: 26)
    p.closeSubpath()
    return p.copy(using: [t])!
}
func xf(_ x: CGFloat, _ y: CGFloat, _ deg: CGFloat) -> CGAffineTransform {
    CGAffineTransform(translationX: x, y: y).rotated(by: deg * .pi / 180)
}
let holeLocal = CGPoint(x: -W/2 + 30, y: 0)
let holeR: CGFloat = 30

func drawTag(_ t: CGAffineTransform, top: CGColor, bottom: CGColor, shadowAlpha: CGFloat) {
    let path = tagPath(t)
    let hole = CGPath(ellipseIn: CGRect(x: holeLocal.x - holeR, y: holeLocal.y - holeR,
                                        width: holeR*2, height: holeR*2), transform: [t])
    let cut = CGMutablePath(); cut.addPath(path); cut.addPath(hole)  // even-odd punches the hole

    ctx.saveGState()
    ctx.addPath(platePath); ctx.clip()
    // Two shadows: a wide soft one for lift, a tight one for contact.
    ctx.setShadow(offset: CGSize(width: 0, height: -30), blur: 60, color: rgb(8, 18, 80, shadowAlpha))
    ctx.addPath(cut); ctx.setFillColor(bottom); ctx.fillPath(using: .evenOdd)
    ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 10, color: rgb(8, 18, 80, shadowAlpha * 0.8))
    ctx.addPath(cut); ctx.fillPath(using: .evenOdd)
    ctx.restoreGState()

    // Body: vertical gradient, then a bright top bevel and a faint bottom edge.
    let box = path.boundingBox
    ctx.saveGState()
    ctx.addPath(cut); ctx.clip(using: .evenOdd)
    ctx.drawLinearGradient(gradient([top, bottom]), start: CGPoint(x: 0, y: box.maxY),
                           end: CGPoint(x: 0, y: box.minY), options: [])
    ctx.addPath(path); ctx.addPath(hole); ctx.setLineWidth(10)
    ctx.replacePathWithStrokedPath(); ctx.clip()
    ctx.drawLinearGradient(gradient([rgb(255, 255, 255, 0.9), rgb(255, 255, 255, 0), rgb(120, 140, 200, 0.35)], [0, 0.45, 1]),
                           start: CGPoint(x: 0, y: box.maxY), end: CGPoint(x: 0, y: box.minY), options: [])
    ctx.restoreGState()

    // Hole gets an inner shadow on its top edge, as if punched through.
    ctx.saveGState()
    ctx.addPath(hole); ctx.clip()
    ctx.setShadow(offset: CGSize(width: 0, height: -5), blur: 6, color: rgb(0, 10, 60, 0.55))
    let ring = CGMutablePath()
    ring.addRect(hole.boundingBox.insetBy(dx: -40, dy: -40)); ring.addPath(hole)
    ctx.addPath(ring); ctx.setFillColor(rgb(0, 0, 0)); ctx.fillPath(using: .evenOdd)
    ctx.restoreGState()
}

// Back tag: tinted, tilted, peeking out above.
drawTag(xf(566, 590, 9), top: rgb(196, 214, 255), bottom: rgb(150, 178, 245), shadowAlpha: 0.35)
// Front tag: white, level.
let front = xf(560, 470, -4)
drawTag(front, top: rgb(255, 255, 255), bottom: rgb(226, 234, 252), shadowAlpha: 0.45)

// ── Eighth note on the front tag ──
ctx.saveGState()
ctx.concatenate(front)
ctx.translateBy(x: -24, y: -10)
let head = CGRect(x: 0, y: -100, width: 104, height: 78)
let headPath = CGPath(ellipseIn: head, transform: nil).copy(using: [
    CGAffineTransform(translationX: head.midX, y: head.midY).rotated(by: -0.38).translatedBy(x: -head.midX, y: -head.midY)
])!
let stemX = head.maxX - 22, stemTop = head.midY + 200
let stem = CGPath(rect: CGRect(x: stemX, y: head.midY, width: 20, height: 200), transform: nil)
let flag = CGMutablePath()
flag.move(to: CGPoint(x: stemX, y: stemTop))
flag.addLine(to: CGPoint(x: stemX + 20, y: stemTop))
flag.addCurve(to: CGPoint(x: stemX + 76, y: stemTop - 132),
              control1: CGPoint(x: stemX + 26, y: stemTop - 50),
              control2: CGPoint(x: stemX + 100, y: stemTop - 70))
flag.addCurve(to: CGPoint(x: stemX + 20, y: stemTop - 78),
              control1: CGPoint(x: stemX + 76, y: stemTop - 100),
              control2: CGPoint(x: stemX + 50, y: stemTop - 82))
flag.addLine(to: CGPoint(x: stemX, y: stemTop - 78))
flag.closeSubpath()
let pieces = [headPath, stem, flag as CGPath]
// Pieces are filled one by one so overlaps can't cancel out into gaps.
func fillNote(_ color: CGColor) { ctx.setFillColor(color); for p in pieces { ctx.addPath(p); ctx.fillPath() } }
// Light edge below the note so it looks pressed into the tag.
ctx.saveGState(); ctx.translateBy(x: 0, y: -3); fillNote(rgb(255, 255, 255)); ctx.restoreGState()
ctx.beginTransparencyLayer(auxiliaryInfo: nil)
fillNote(rgb(0, 0, 0))
ctx.setBlendMode(.sourceIn)
ctx.drawLinearGradient(gradient([rgb(70, 118, 255), rgb(36, 70, 214)]),
                       start: CGPoint(x: 0, y: stemTop), end: CGPoint(x: 0, y: head.minY),
                       options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
ctx.endTransparencyLayer()
ctx.restoreGState()

let png = NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
try! png.write(to: URL(fileURLWithPath: out))
print("✓ \(out)")
