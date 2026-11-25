// Compile against a Release ConversionCore module from either version, then run prepare once and run once per build.
import ConversionCore
import CoreGraphics
import CryptoKit
import Darwin
import Foundation
import ImageIO
import UniformTypeIdentifiers

let arguments = CommandLine.arguments
guard arguments.count == 3, ["prepare", "run"].contains(arguments[1]) else {
    throw CocoaError(.fileReadInvalidFileName)
}
let folder = URL(fileURLWithPath: arguments[2], isDirectory: true)
let input = folder.appendingPathComponent("Synthetic 24MP.png")
let width = 6000
let height = 4000
if arguments[1] == "prepare" {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    guard !FileManager.default.fileExists(atPath: input.path) else { throw CocoaError(.fileWriteFileExists) }
    guard let canvas = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                 space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
          let data = canvas.data?.assumingMemoryBound(to: UInt8.self) else { throw CocoaError(.fileWriteUnknown) }
    var noise: UInt32 = 0xA043185B
    for y in 0..<height {
        for x in 0..<width {
            noise ^= noise << 13
            noise ^= noise >> 17
            noise ^= noise << 5
            let index = 4 * (y * width + x)
            let grain = Int(noise & 63)
            data[index] = UInt8(24 + x * 112 / width + grain)
            data[index + 1] = UInt8(32 + y * 112 / height + grain)
            data[index + 2] = UInt8(60 + x * 96 / width + grain)
            data[index + 3] = 255
        }
    }
    guard let image = canvas.makeImage(), let dest = CGImageDestinationCreateWithURL(input as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        throw CocoaError(.fileWriteUnknown)
    }
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileWriteUnknown) }
    print("Generated 6000 × 4000 RGB test source.")
} else {
    // Each run uses a private directory under the supplied fixture folder, which can hold other runs.
    let output = folder.appendingPathComponent("profile-" + UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: output, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: output) }
    func digest() throws -> SHA256.Digest { try SHA256.hash(data: Data(contentsOf: input, options: .mappedIfSafe)) }
    let initial = try digest()
    for i in 1...3 {
        try autoreleasepool {
            let start = ProcessInfo.processInfo.systemUptime
            let cpu = clock()
            let file = try ConversionEngine().convert(input, to: .jpeg, directory: output)
            let elapsed = ProcessInfo.processInfo.systemUptime - start
            let used = Double(clock() - cpu) / Double(CLOCKS_PER_SEC)
            let bytes = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            var stats = rusage()
            getrusage(RUSAGE_SELF, &stats)
            print(String(format: "run %d wall %.3f s CPU %.3f s peak RSS %.1f MiB JPEG %d bytes", i, elapsed, used, Double(stats.ru_maxrss) / 1048576, bytes))
            guard let src = CGImageSourceCreateWithURL(file as CFURL, nil),
                  CGImageSourceGetType(src) as String? == UTType.jpeg.identifier,
                  let pixels = CGImageSourceCreateImageAtIndex(src, 0, nil),
                  pixels.width == width, pixels.height == height else { throw CocoaError(.fileReadCorruptFile) }
        }
    }
    guard try digest() == initial else { throw CocoaError(.fileReadCorruptFile) }
    print("Unchanged source verified by SHA-256.")
}
