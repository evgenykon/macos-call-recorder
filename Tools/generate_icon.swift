// Generates the Call Recorder app icon (1024x1024 PNG) using CoreGraphics.
// Usage: swift Tools/generate_icon.swift <output.png>
import AppKit
import CoreGraphics

let args = CommandLine.arguments
guard args.count > 1 else {
    FileHandle.standardError.write(Data("usage: generate_icon.swift <output.png>\n".utf8))
    exit(1)
}
let outputPath = args[1]

let size = 1024
let colorSpace = CGColorSpaceCreateDeviceRGB()
guard let ctx = CGContext(
    data: nil,
    width: size,
    height: size,
    bitsPerComponent: 8,
    bytesPerRow: 0,
    space: colorSpace,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else {
    FileHandle.standardError.write(Data("failed to create bitmap context\n".utf8))
    exit(1)
}

// MARK: Background squircle (macOS style: ~100pt margin, ~185pt corner radius)

let margin: CGFloat = 100
let canvas: CGFloat = 1024
let cardRect = CGRect(x: margin, y: margin, width: canvas - margin * 2, height: canvas - margin * 2)
let card = CGPath(roundedRect: cardRect, cornerWidth: 190, cornerHeight: 190, transform: nil)

ctx.saveGState()
ctx.addPath(card)
ctx.clip()

let bgColors = [
    CGColor(red: 0.19, green: 0.26, blue: 0.42, alpha: 1),
    CGColor(red: 0.07, green: 0.10, blue: 0.17, alpha: 1)
] as CFArray
let bgGradient = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0, 1])!
ctx.drawLinearGradient(
    bgGradient,
    start: CGPoint(x: canvas / 2, y: cardRect.maxY),
    end: CGPoint(x: canvas / 2, y: cardRect.minY),
    options: []
)

// Soft diagonal highlight in the top-left corner
let glowColors = [
    CGColor(red: 1, green: 1, blue: 1, alpha: 0.16),
    CGColor(red: 1, green: 1, blue: 1, alpha: 0.0)
] as CFArray
let glow = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0, 1])!
ctx.drawRadialGradient(
    glow,
    startCenter: CGPoint(x: 300, y: cardRect.maxY - 120),
    startRadius: 0,
    endCenter: CGPoint(x: 300, y: cardRect.maxY - 120),
    endRadius: 460,
    options: []
)
ctx.restoreGState()

// Thin inner border for depth
ctx.saveGState()
ctx.addPath(CGPath(roundedRect: cardRect.insetBy(dx: 5, dy: 5), cornerWidth: 185, cornerHeight: 185, transform: nil))
ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.12))
ctx.setLineWidth(8)
ctx.strokePath()
ctx.restoreGState()

// MARK: Red record disc

let center = CGPoint(x: canvas / 2, y: canvas / 2)
let discRadius: CGFloat = 258

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -16), blur: 48, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.5))
ctx.addEllipse(in: CGRect(x: center.x - discRadius, y: center.y - discRadius, width: discRadius * 2, height: discRadius * 2))

let discColors = [
    CGColor(red: 1.0, green: 0.42, blue: 0.40, alpha: 1),
    CGColor(red: 0.86, green: 0.13, blue: 0.20, alpha: 1),
    CGColor(red: 0.68, green: 0.08, blue: 0.15, alpha: 1)
] as CFArray
let discGradient = CGGradient(colorsSpace: colorSpace, colors: discColors, locations: [0, 0.55, 1])!
ctx.clip()
ctx.drawLinearGradient(
    discGradient,
    start: CGPoint(x: center.x - discRadius * 0.6, y: center.y + discRadius),
    end: CGPoint(x: center.x + discRadius * 0.4, y: center.y - discRadius),
    options: []
)
ctx.restoreGState()

// Highlight arc on the disc top
ctx.saveGState()
ctx.addEllipse(in: CGRect(x: center.x - discRadius, y: center.y - discRadius, width: discRadius * 2, height: discRadius * 2))
ctx.clip()
let sheenColors = [
    CGColor(red: 1, green: 1, blue: 1, alpha: 0.35),
    CGColor(red: 1, green: 1, blue: 1, alpha: 0.0)
] as CFArray
let sheen = CGGradient(colorsSpace: colorSpace, colors: sheenColors, locations: [0, 1])!
ctx.drawRadialGradient(
    sheen,
    startCenter: CGPoint(x: center.x - 60, y: center.y + discRadius * 0.72),
    startRadius: 0,
    endCenter: CGPoint(x: center.x - 60, y: center.y + discRadius * 0.72),
    endRadius: 190,
    options: []
)
ctx.restoreGState()

// MARK: White waveform bars

let barWidth: CGFloat = 46
let barGap: CGFloat = 36
let barHeights: [CGFloat] = [140, 280, 430, 280, 140]
let totalWidth = CGFloat(barHeights.count) * barWidth + CGFloat(barHeights.count - 1) * barGap
var x = center.x - totalWidth / 2

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 14, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.25))
for height in barHeights {
    let rect = CGRect(x: x, y: center.y - height / 2, width: barWidth, height: height)
    ctx.addPath(CGPath(roundedRect: rect, cornerWidth: barWidth / 2, cornerHeight: barWidth / 2, transform: nil))
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    ctx.fillPath()
    x += barWidth + barGap
}
ctx.restoreGState()

// MARK: Save PNG

guard let image = ctx.makeImage() else {
    FileHandle.standardError.write(Data("failed to render image\n".utf8))
    exit(1)
}
let rep = NSBitmapImageRep(cgImage: image)
guard let png = rep.representation(using: .png, properties: [:]) else {
    FileHandle.standardError.write(Data("failed to encode PNG\n".utf8))
    exit(1)
}
let url = URL(fileURLWithPath: outputPath)
try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
do {
    try png.write(to: url)
    print("icon written: \(outputPath)")
} catch {
    FileHandle.standardError.write(Data("write failed: \(error)\n".utf8))
    exit(1)
}
