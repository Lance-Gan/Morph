// Run from the repository root. Touches only synthetic inputs in prepare mode.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

struct CheckFailure: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

func check(_ condition: Bool, _ message: String) throws {
    if !condition { throw CheckFailure(message: message) }
}

func run() throws {
    let fm = FileManager.default
    let root = URL(fileURLWithPath: fm.currentDirectoryPath, isDirectory: true)
    let fixture = root.appendingPathComponent("tests/fixtures/red-white-64x32.heic")
    let names = ["Coast Study", "Field Notes"]
    let args = Array(CommandLine.arguments.dropFirst())
    if args == ["prepare"] {
        let directory = root.appendingPathComponent("build/FinderQA-" + UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        for name in names {
            try fm.copyItem(at: fixture, to: directory.appendingPathComponent(name + ".heic"))
        }
        print(directory.path)
        return
    }
    try check(args.count == 2 && args.first == "verify", "Usage: swift scripts/finder-check.swift prepare | verify <fixture directory>")
    let directory = URL(fileURLWithPath: args[1], isDirectory: true)
    let original = try Data(contentsOf: fixture)
    for name in names {
        let input = directory.appendingPathComponent(name + ".heic")
        try check(try Data(contentsOf: input) == original, name + " source changed")
        let output = directory.appendingPathComponent(name + ".jpg")
        let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        guard let reader = CGImageSourceCreateWithURL(output as CFURL, nil),
              CGImageSourceGetType(reader) as String? == UTType.jpeg.identifier,
              let image = CGImageSourceCreateImageAtIndex(reader, 0, options),
              CGImageSourceGetStatusAtIndex(reader, 0) == .statusComplete else {
            throw CheckFailure(message: "JPEG decode failed for " + name)
        }
        try check(image.width == 64 && image.height == 32, "Unexpected JPEG dimensions")
        print(name + ".jpg: JPEG decoded at 64 × 32, HEIC byte-identical to fixture")
    }
    let pdf = directory.appendingPathComponent("Coast Study.pdf")
    guard let document = CGPDFDocument(pdf as CFURL), document.numberOfPages == 1,
          let page = document.page(at: 1), page.getBoxRect(.mediaBox).size == CGSize(width: 64, height: 32) else {
        throw CheckFailure(message: "Single-page PDF verification failed")
    }
    print("Coast Study.pdf: PDF opened, 1 page at 64 × 32 points")
}

do {
    try run()
} catch {
    FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
    exit(1)
}
