#!/usr/bin/env swift
// Tag Editor app icon — macOS-native rounded squircle plate with a music tag.
// Renders AppIcon.png (1024×1024) with proper Big Sur–style inset + shadow.
import AppKit
import CoreGraphics

let size = 1024
let sz = CGFloat(size)
let mid = sz / 2

let cs = CGColorSpaceCreateDeviceRGB()
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                    bytesPerRow: 0, space: cs,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.setShouldAntialias(true)
ctx.interpolationQuality = .high

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: r/255, green: g/255, blue: b/255, alpha: a)
}

// ── Squircle (continuous corner) path, Apple-style ──
func squircle(rect: CGRect, n: CGFloat = 5) -> CGPath {
    let a = rect.width / 2, b = rect.height / 2
    let cx = rect.midX, cy = rect.midY
    let path = CGMutablePath()
    let steps = 720
    for i in 0...steps {
        let t = CGFloat(i) / CGFloat(steps) * 2 * .pi
        let ct = cos(t), st = sin(t)
        let x = cx + a * pow(abs(ct), 2/n) * (ct < 0 ? -1 : 1)
        let y = cy + b * pow(abs(st), 2/n) * (st < 0 ? -1 : 1)
        i == 0 ? path.move(to: CGPoint(x: x, y: y)) : path.addLine(to: CGPoint(x: x, y: y))
    }
    path.closeSubpath()
    return path
}

// macOS icon grid: 824×824 content area inside a 1024 canvas.
let plateSide: CGFloat = 824
let plate = CGRect(x: (sz - plateSide)/2, y: (sz - plateSide)/2 + 12,
                   width: plateSide, height: plateSide)
let platePath = squircle(rect: plate)

// ── Ambient drop shadow under the plate ──
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 46,
              color: rgb(10, 20, 60, 0.35))
ctx.setFillColor(rgb(0, 0, 0, 1))
ctx.addPath(platePath)
ctx.fillPath()
ctx.restoreGState()

// ── Plate gradient: violet-indigo → vivid blue ──
ctx.saveGState()
ctx.addPath(platePath)
ctx.clip()

let plateGradient = CGGradient(colorsSpace: cs, colors: [
    rgb(122, 132, 255),   // top-left light indigo
    rgb(62, 96, 245),
    rgb(28, 56, 214),     // bottom-right deep blue
] as CFArray, locations: [0, 0.52, 1])!
ctx.drawLinearGradient(plateGradient,
                       start: CGPoint(x: plate.minX, y: plate.maxY),
                       end: CGPoint(x: plate.maxX, y: plate.minY),
                       options: [])

// Soft top sheen
let sheen = CGGradient(colorsSpace: cs, colors: [
    rgb(255, 255, 255, 0.28),
    rgb(255, 255, 255, 0.0),
] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(sheen,
                       startCenter: CGPoint(x: plate.midX, y: plate.maxY + 60), startRadius: 0,
                       endCenter: CGPoint(x: plate.midX, y: plate.maxY + 60), endRadius: plateSide * 0.85,
                       options: [])

// Faint bottom vignette for depth
let vignette = CGGradient(colorsSpace: cs, colors: [
    rgb(8, 20, 90, 0.0),
    rgb(8, 20, 90, 0.30),
] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(vignette,
                       start: CGPoint(x: plate.midX, y: plate.midY),
                       end: CGPoint(x: plate.midX, y: plate.minY),
                       options: [])
ctx.restoreGState()

// ── Inner top highlight stroke (glass edge) ──
ctx.saveGState()
ctx.addPath(platePath)
ctx.clip()
ctx.addPath(platePath)
ctx.setStrokeColor(rgb(255, 255, 255, 0.45))
ctx.setLineWidth(6)
ctx.strokePath()
ctx.restoreGState()

// ── The tag: rounded pentagon, tilted ──
let tagW: CGFloat = 470     // body width (before tip)
let tagH: CGFloat = 360
let tipLen: CGFloat = 150
let corner: CGFloat = 62

func tagPath() -> CGPath {
    let p = CGMutablePath()
    let l = -tagW/2, r = tagW/2, t = tagH/2, b = -tagH/2
    let tipX = l - tipLen
    let tipHalf: CGFloat = 34   // half-height of the tip opening on the body edge

    // Sharp point at the tip, straight edges up to the rounded body corners.
    p.move(to: CGPoint(x: tipX, y: 0))
    p.addLine(to: CGPoint(x: l, y: tipHalf))
    p.addLine(to: CGPoint(x: l, y: t - corner))
    p.addArc(tangent1End: CGPoint(x: l, y: t), tangent2End: CGPoint(x: l + corner, y: t), radius: corner)
    p.addLine(to: CGPoint(x: r - corner, y: t))
    p.addArc(tangent1End: CGPoint(x: r, y: t), tangent2End: CGPoint(x: r, y: t - corner), radius: corner)
    p.addLine(to: CGPoint(x: r, y: b + corner))
    p.addArc(tangent1End: CGPoint(x: r, y: b), tangent2End: CGPoint(x: r - corner, y: b), radius: corner)
    p.addLine(to: CGPoint(x: l + corner, y: b))
    p.addArc(tangent1End: CGPoint(x: l, y: b), tangent2End: CGPoint(x: l, y: b + corner), radius: corner)
    p.addLine(to: CGPoint(x: l, y: -tipHalf))
    p.closeSubpath()
    return p
}

// Tilt the tag slightly and center it on the plate.
var tagTransform = CGAffineTransform(translationX: mid + 34, y: mid + 6)
    .rotated(by: -14 * .pi / 180)
let tag = tagPath().copy(using: &tagTransform)!

// Shadow beneath the tag
ctx.saveGState()
ctx.addPath(platePath)
ctx.clip()
ctx.setShadow(offset: CGSize(width: -6, height: -20), blur: 44,
              color: rgb(6, 16, 74, 0.5))
ctx.setFillColor(rgb(255, 255, 255))
ctx.addPath(tag)
ctx.fillPath()
ctx.restoreGState()

// Tag fill: subtle white gradient so it isn't flat
ctx.saveGState()
ctx.addPath(tag)
ctx.clip()
let tagFill = CGGradient(colorsSpace: cs, colors: [
    rgb(255, 255, 255),
    rgb(228, 236, 255),
] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(tagFill,
                       start: CGPoint(x: mid - 200, y: mid + 240),
                       end: CGPoint(x: mid + 240, y: mid - 220),
                       options: [])
ctx.restoreGState()

// ── Punch hole near the tip (shows the plate through it) ──
func tagPoint(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
    CGPoint(x: x, y: y).applying(tagTransform)
}

let holeR: CGFloat = 40
let holeC = tagPoint(-tagW/2 + 74, 0)
ctx.saveGState()
ctx.addPath(platePath)
ctx.clip()
ctx.setBlendMode(.destinationOut)
ctx.fillEllipse(in: CGRect(x: holeC.x - holeR, y: holeC.y - holeR, width: holeR*2, height: holeR*2))
ctx.restoreGState()

// Repaint the plate gradient inside the hole (destinationOut cut through everything)
ctx.saveGState()
ctx.addPath(CGPath(ellipseIn: CGRect(x: holeC.x - holeR, y: holeC.y - holeR,
                                     width: holeR*2, height: holeR*2), transform: nil))
ctx.clip()
ctx.drawLinearGradient(plateGradient,
                       start: CGPoint(x: plate.minX, y: plate.maxY),
                       end: CGPoint(x: plate.maxX, y: plate.minY),
                       options: [])
// inner shadow ring in the hole
ctx.setStrokeColor(rgb(8, 20, 90, 0.35))
ctx.setLineWidth(10)
ctx.strokeEllipse(in: CGRect(x: holeC.x - holeR, y: holeC.y - holeR, width: holeR*2, height: holeR*2))
ctx.restoreGState()

// ── Beamed eighth notes inside the tag ──
let noteBlue = rgb(37, 74, 220)
ctx.saveGState()
ctx.addPath(tag)
ctx.clip()
ctx.concatenate(tagTransform)

let headRX: CGFloat = 58, headRY: CGFloat = 44
let stemW: CGFloat = 20
let leftHead = CGPoint(x: 20, y: -74)
let rightHead = CGPoint(x: 200, y: -30)
let stemTopY: CGFloat = 128

ctx.setFillColor(noteBlue)

// Note heads (tilted ellipses)
for c in [leftHead, rightHead] {
    ctx.saveGState()
    ctx.translateBy(x: c.x, y: c.y)
    ctx.rotate(by: -18 * .pi / 180)
    ctx.fillEllipse(in: CGRect(x: -headRX, y: -headRY, width: headRX*2, height: headRY*2))
    ctx.restoreGState()
}

// Stems
ctx.fill(CGRect(x: leftHead.x + headRX - stemW, y: leftHead.y,
                width: stemW, height: stemTopY - leftHead.y))
ctx.fill(CGRect(x: rightHead.x + headRX - stemW, y: rightHead.y,
                width: stemW, height: stemTopY + 44 - rightHead.y))

// Beam connecting the two stems
let beam = CGMutablePath()
let bx1 = leftHead.x + headRX - stemW
let bx2 = rightHead.x + headRX
beam.move(to: CGPoint(x: bx1, y: stemTopY))
beam.addLine(to: CGPoint(x: bx2, y: stemTopY + 44))
beam.addLine(to: CGPoint(x: bx2, y: stemTopY + 44 - 40))
beam.addLine(to: CGPoint(x: bx1, y: stemTopY - 40))
beam.closeSubpath()
ctx.addPath(beam)
ctx.fillPath()

ctx.restoreGState()

// ── Write PNG ──
let img = ctx.makeImage()!
let rep = NSBitmapImageRep(cgImage: img)
let png = rep.representation(using: .png, properties: [:])!
let out = URL(fileURLWithPath: NSHomeDirectory() + "/TagEditor/AppIcon.png")
try! png.write(to: out)
print("✓ \(out.path)")
