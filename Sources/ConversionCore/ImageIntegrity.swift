import Darwin
import Foundation
import UniformTypeIdentifiers
import zlib

/// ImageIO can recover partial rows and still report a complete source. Check the
/// container before offering a conversion that could silently bake in missing pixels.
enum ImageIntegrity {
    static func validate(_ data: Data, type: String) throws {
        if type == UTType.png.identifier {
            try data.withUnsafeBytes(validatePNG)
        } else if type == UTType.jpeg.identifier {
            try data.withUnsafeBytes(validateJPEG)
        } else if type == UTType.webP.identifier {
            try data.withUnsafeBytes(validateWebP)
        }
    }

    private static func validatePNG(_ bytes: UnsafeRawBufferPointer) throws {
        var offset = 8 // signature has already been recognized by ImageIO
        while offset + 12 <= bytes.count {
            try Task.checkCancellation()
            let length = Int(UInt32(bigEndian: bytes.loadUnaligned(fromByteOffset: offset, as: UInt32.self)))
            let next = offset + 12 + length
            guard next <= bytes.count else { throw ConversionError.damaged }
            let chunk = bytes.bindMemory(to: UInt8.self).baseAddress!.advanced(by: offset + 4)
            let storedCRC = UInt32(bigEndian: bytes.loadUnaligned(fromByteOffset: next - 4, as: UInt32.self))
            guard crc32(0, chunk, UInt32(length + 4)) == storedCRC else { throw ConversionError.damaged }
            if bytes[(offset + 4)..<(offset + 8)].elementsEqual("IEND".utf8) {
                guard length == 0 else { throw ConversionError.damaged }
                return
            }
            offset = next
        }
        throw ConversionError.damaged
    }

    private static func validateWebP(_ bytes: UnsafeRawBufferPointer) throws {
        guard bytes.count >= 12 else { throw ConversionError.damaged }
        let end = 8 + Int(UInt32(littleEndian: bytes.loadUnaligned(fromByteOffset: 4, as: UInt32.self)))
        guard end <= bytes.count, end >= 20 else { throw ConversionError.damaged }
        var offset = 12
        while offset < end {
            try Task.checkCancellation()
            guard end - offset >= 8 else { throw ConversionError.damaged }
            let chunk = bytes[offset..<(offset + 4)]
            let length = Int(UInt32(littleEndian: bytes.loadUnaligned(fromByteOffset: offset + 4, as: UInt32.self)))
            let next = offset + 8 + length + (length % 2)
            guard next <= end else { throw ConversionError.damaged }
            if chunk.elementsEqual("ANIM".utf8) || chunk.elementsEqual("ANMF".utf8) { throw ConversionError.pages }
            offset = next
        }
    }

    private static func validateJPEG(_ bytes: UnsafeRawBufferPointer) throws {
        // Skip length-prefixed metadata, which can contain a separate thumbnail
        // with its own end marker. Respect stuffed bytes and restart markers in scans.
        guard bytes.count >= 4, let start = bytes.baseAddress else { throw ConversionError.damaged }
        var offset = 2
        var inScan = false
        var sawScan = false
        while offset < bytes.count {
            try Task.checkCancellation()
            if inScan {
                guard let prefix = memchr(start.advanced(by: offset), 0xff, bytes.count - offset)
                else { throw ConversionError.damaged }
                offset = start.distance(to: UnsafeRawPointer(prefix))
            }
            guard bytes[offset] == 0xff else { throw ConversionError.damaged }
            repeat { offset += 1 } while offset < bytes.count && bytes[offset] == 0xff
            guard offset < bytes.count else { throw ConversionError.damaged }
            let marker = bytes[offset]
            offset += 1
            if marker == 0xd9 {
                guard sawScan else { throw ConversionError.damaged }
                return
            }
            if inScan && (marker == 0 || (0xd0...0xd7).contains(marker)) { continue }
            if marker == 0x01 { continue } // stand-alone TEM
            guard offset + 2 <= bytes.count else { throw ConversionError.damaged }
            let length = Int(UInt16(bigEndian: bytes.loadUnaligned(fromByteOffset: offset, as: UInt16.self)))
            guard length >= 2, offset + length <= bytes.count else { throw ConversionError.damaged }
            // DNL can occur inside entropy-coded data without ending the scan.
            inScan = marker == 0xda || (inScan && marker == 0xdc)
            sawScan = sawScan || marker == 0xda
            offset += length
        }
        throw ConversionError.damaged
    }
}
