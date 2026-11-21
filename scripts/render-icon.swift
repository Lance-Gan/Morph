// Run from the repository root: swift scripts/render-icon.swift
// Generate an original layered-paper mark with Core Graphics at each macOS icon size.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let base = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let folder = base.appendingPathComponent("build/IconQA/Morph.iconset")
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
let space = CGColorSpace(name: CGColorSpace.sRGB)!
func rgb(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
}
func fillGradient(_ ctx: CGContext, _ shape: CGPath, _ colors: [CGColor], from: CGPoint, to: CGPoint) {
    ctx.saveGState()
    ctx.addPath(shape)
    ctx.clip()
    let gradient = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil)!
    ctx.drawLinearGradient(gradient, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.restoreGState()
}

// Coordinates use an upward vertical axis. The upper sheet has a turned right corner.
func sheet(_ bottom: CGFloat) -> CGPath {
    let p = CGMutablePath()
    p.move(to: CGPoint(x: 64, y: bottom + 43))
    p.addQuadCurve(to: CGPoint(x: 64, y: bottom + 51), control: CGPoint(x: 57, y: bottom + 47))
    p.addLine(to: CGPoint(x: 122, y: bottom + 89))
    p.addQuadCurve(to: CGPoint(x: 134, y: bottom + 89), control: CGPoint(x: 128, y: bottom + 93))
    p.addLine(to: CGPoint(x: 192, y: bottom + 51))
    p.addQuadCurve(to: CGPoint(x: 192, y: bottom + 43), control: CGPoint(x: 199, y: bottom + 47))
    p.addLine(to: CGPoint(x: 134, y: bottom + 5))
    p.addQuadCurve(to: CGPoint(x: 122, y: bottom + 5), control: CGPoint(x: 128, y: bottom + 1))
    p.closeSubpath()
    return p
}

func render(size: Int, to url: URL) throws {
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
                        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let scale = CGFloat(size) / 256
    ctx.scaleBy(x: scale, y: scale)
    let body = CGPath(roundedRect: CGRect(x: 21, y: 22, width: 214, height: 214),
                      cornerWidth: 48, cornerHeight: 48, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -3 * scale), blur: 5 * scale,
                  color: rgb(0.06, 0.11, 0.29, 0.35))
    ctx.setFillColor(rgb(0.14, 0.24, 0.65))
    ctx.addPath(body)
    ctx.fillPath()
    ctx.restoreGState()
    fillGradient(ctx, body, [rgb(0.08, 0.53, 0.92), rgb(0.16, 0.32, 0.82), rgb(0.24, 0.15, 0.60)],
                 from: CGPoint(x: 48, y: 234), to: CGPoint(x: 207, y: 20))

    let lower = sheet(54)
    fillGradient(ctx, lower, [rgb(0.45, 0.97, 0.99), rgb(0.20, 0.76, 0.95)],
                 from: CGPoint(x: 94, y: 140), to: CGPoint(x: 154, y: 55))
    let upper = sheet(105)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -2 * scale), blur: 3 * scale,
                  color: rgb(0, 0.12, 0.44, 0.28))
    ctx.setFillColor(rgb(0.98, 1, 1))
    ctx.addPath(upper)
    ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(upper)
    ctx.clip()
    let fold = CGMutablePath()
    fold.move(to: CGPoint(x: 168, y: 172))
    fold.addLine(to: CGPoint(x: 150, y: 143))
    fold.addQuadCurve(to: CGPoint(x: 153, y: 139), control: CGPoint(x: 147, y: 139))
    fold.addLine(to: CGPoint(x: 197, y: 153))
    fold.closeSubpath()
    ctx.addPath(fold)
    ctx.setFillColor(rgb(0.65, 0.83, 0.99))
    ctx.fillPath()
    ctx.restoreGState()

    let output = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(output, ctx.makeImage()!, nil)
    guard CGImageDestinationFinalize(output) else { throw CocoaError(.fileWriteUnknown) }
}

for points in [16, 32, 128, 256, 512] {
    for density in [1, 2] {
        let suffix = density == 2 ? "@2x" : ""
        try render(size: points * density, to: folder.appendingPathComponent("icon_\(points)x\(points)\(suffix).png"))
    }
}
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", "-o", base.appendingPathComponent("Resources/Morph.icns").path, folder.path]
try iconutil.run()
iconutil.waitUntilExit()
exit(iconutil.terminationStatus)
