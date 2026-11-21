import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// A small, locally generated landscape. The sample and its derived files live together.
enum PanelSample {
    static func create() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("Morph-Sample-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        let url = directory.appendingPathComponent("Alpine Study.png")
        let width = 320, height = 192
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                  bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
            throw CocoaError(.fileWriteUnknown)
        }
        ctx.setFillColor(red: 0.98, green: 0.89, blue: 0.73, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.setFillColor(red: 0.91, green: 0.42, blue: 0.24, alpha: 1)
        ctx.fillEllipse(in: CGRect(x: 206, y: 97, width: 58, height: 58))
        for (peak, color) in [(CGPoint(x: 62, y: 120), CGColor(srgbRed: 0.32, green: 0.55, blue: 0.51, alpha: 1)),
                              (CGPoint(x: 178, y: 92), CGColor(srgbRed: 0.12, green: 0.36, blue: 0.36, alpha: 1))] {
            ctx.setFillColor(color)
            ctx.move(to: CGPoint(x: peak.x - 160, y: 0))
            ctx.addLine(to: peak)
            ctx.addLine(to: CGPoint(x: peak.x + 160, y: 0))
            ctx.fillPath()
        }
        guard let image = ctx.makeImage(),
              let writer = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        CGImageDestinationAddImage(writer, image, nil)
        guard CGImageDestinationFinalize(writer) else { throw CocoaError(.fileWriteUnknown) }
        return url
    }
}
