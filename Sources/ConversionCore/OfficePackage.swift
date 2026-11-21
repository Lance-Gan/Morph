import Foundation
import zlib

/// Office packages are ZIP containers. Read named, bounded parts in memory;
/// never extract archive paths into the file system.
struct OfficePackage {
    struct Entry {
        let method: UInt16
        let checksum: UInt32
        let packed, unpacked, header: Int
    }
    let data: Data
    let entries: [String: Entry]

    init(_ data: Data) throws {
        guard data.count >= 22 else { throw ContentError.package }
        let start = max(0, data.count - 65557)
        guard let end = stride(from: data.count - 22, through: start, by: -1).first(where: {
            data.word32($0) == 0x06054b50 && $0 + 22 + Int(data.word16($0 + 20)) == data.count
        }), data.word32(end + 4) == 0 else { throw ContentError.package }
        let count = Int(data.word16(end + 10))
        guard count <= 4096, count == Int(data.word16(end + 8)) else { throw ContentError.limit }
        var offset = Int(data.word32(end + 16))
        guard offset + Int(data.word32(end + 12)) == end else { throw ContentError.package }
        var found = [String: Entry]()
        for _ in 0..<count {
            guard offset + 46 <= end, data.word32(offset) == 0x02014b50,
                  data.word16(offset + 8) & 1 == 0 else { throw ContentError.package }
            let length = Int(data.word16(offset + 28))
            let next = offset + 46 + length + Int(data.word16(offset + 30)) + Int(data.word16(offset + 32))
            guard next <= end, let path = String(data: data[offset+46..<offset+46+length], encoding: .utf8),
                  found[path] == nil else { throw ContentError.package }
            found[path] = Entry(method: data.word16(offset + 10), checksum: data.word32(offset + 16),
                                packed: Int(data.word32(offset + 20)), unpacked: Int(data.word32(offset + 24)),
                                header: Int(data.word32(offset + 42)))
            offset = next
        }
        guard offset == end else { throw ContentError.package }
        self.data = data
        entries = found
    }

    func part(_ name: String, maxBytes: Int = 8 * 1024 * 1024) throws -> Data {
        guard let e = entries[name], e.header + 30 <= data.count, data.word32(e.header) == 0x04034b50 else { throw ContentError.package }
        guard e.unpacked <= maxBytes else { throw ContentError.limit }
        let begin = e.header + 30 + Int(data.word16(e.header + 26)) + Int(data.word16(e.header + 28))
        guard begin + e.packed <= data.count else { throw ContentError.package }
        let packed = data.subdata(in: begin..<begin+e.packed)
        let result: Data
        switch e.method {
        case 0:
            guard e.unpacked == e.packed else { throw ContentError.package }
            result = packed
        case 8:
            var output = Data(count: max(1, e.unpacked))
            let ok = output.withUnsafeMutableBytes { (out: UnsafeMutableRawBufferPointer) in
                packed.withUnsafeBytes { (input: UnsafeRawBufferPointer) in
                    var stream = z_stream()
                    guard inflateInit2_(&stream, -MAX_WBITS, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK else { return false }
                    defer { inflateEnd(&stream) }
                    stream.next_in = UnsafeMutablePointer(mutating: input.bindMemory(to: UInt8.self).baseAddress)
                    stream.avail_in = UInt32(input.count)
                    stream.next_out = out.bindMemory(to: UInt8.self).baseAddress
                    stream.avail_out = UInt32(out.count)
                    return inflate(&stream, Z_FINISH) == Z_STREAM_END && stream.total_out == e.unpacked && stream.total_in == e.packed
                }
            }
            guard ok else { throw ContentError.package }
            result = output.prefix(e.unpacked)
        default: throw ContentError.package
        }
        guard result.crc == e.checksum else { throw ContentError.package }
        return result
    }

    static func encode(_ parts: [String: Data]) throws -> Data {
        guard parts.count <= 4096 else { throw ContentError.limit }
        var archive = Data(), index = Data()
        for key in parts.keys.sorted() {
            try Task.checkCancellation()
            let name = Data(key.utf8), value = parts[key]!
            guard archive.count + value.count <= 96 * 1024 * 1024, name.count <= Int(UInt16.max) else { throw ContentError.limit }
            let offset = UInt32(archive.count)
            let size = UInt32(value.count)
            var common = Data()
            common.appendWord(UInt16(20)) // required ZIP version
            common.appendWord(UInt16(0x800)) // UTF-8 file names
            common.appendWord(UInt16(0)) // stored
            common.appendWord(UInt16(0)); common.appendWord(UInt16(0x21)) // 1980-01-01
            common.appendWord(value.crc)
            common.appendWord(size); common.appendWord(size)
            common.appendWord(UInt16(name.count)); common.appendWord(UInt16(0))
            archive.appendWord(UInt32(0x04034b50)); archive.append(common); archive.append(name); archive.append(value)
            index.appendWord(UInt32(0x02014b50)); index.appendWord(UInt16(20)); index.append(common)
            index.append(contentsOf: repeatElement(0, count: 10))
            index.appendWord(offset); index.append(name)
        }
        let offset = UInt32(archive.count)
        archive.append(index)
        archive.appendWord(UInt32(0x06054b50)); archive.appendWord(UInt32(0))
        archive.appendWord(UInt16(parts.count)); archive.appendWord(UInt16(parts.count))
        archive.appendWord(UInt32(index.count)); archive.appendWord(offset); archive.appendWord(UInt16(0))
        return archive
    }
}

private extension Data {
    func word16(_ i: Int) -> UInt16 {
        UInt16(self[i]) | UInt16(self[i + 1]) << 8
    }
    func word32(_ i: Int) -> UInt32 {
        UInt32(word16(i)) | UInt32(word16(i + 2)) << 16
    }
    var crc: UInt32 {
        withUnsafeBytes { UInt32(crc32(0, $0.bindMemory(to: UInt8.self).baseAddress, UInt32(count))) }
    }
    mutating func appendWord<T: FixedWidthInteger>(_ value: T) {
        Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) }
    }
}
