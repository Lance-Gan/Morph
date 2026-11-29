import Darwin
import Foundation

public enum LocalFileIO {
    /// A durable queue may journal the verified inode and intended name immediately before rename.
    @TaskLocal public static var willPublish: (@Sendable (_ staged: URL, _ output: URL) throws -> Void)?

    public static func read(_ url: URL, limit: Int = 128 * 1024 * 1024) throws -> Data {
        try Task.checkCancellation()
        // Pin the opened file. A renamed input, directory, FIFO or link cannot redirect decoding.
        guard url.isFileURL, url.host(percentEncoded: false).map({ $0.isEmpty || $0 == "localhost" }) ?? true,
              !url.path.contains("\0") else { throw ConversionError.file }
        let fd = open(url.path, O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else {
            let failure = errno
            if failure == EACCES || failure == EPERM { throw CocoaError(.fileReadNoPermission) }
            throw ConversionError.file
        }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? handle.close() }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG else { throw ConversionError.file }
        guard info.st_size <= limit else { throw ConversionError.size }
        guard info.st_size > 0 else { throw ConversionError.damaged }
        var data = Data()
        data.reserveCapacity(Int(info.st_size))
        while let chunk = try handle.read(upToCount: 1024 * 1024), !chunk.isEmpty {
            try Task.checkCancellation()
            guard data.count + chunk.count <= limit else { throw ConversionError.size }
            data.append(chunk)
        }
        return data
    }

    /// Staging shares the destination volume. Writers must reopen and validate before returning.
    public static func publish(input: URL, directory destination: URL? = nil, fileExtension: String, baseName: String? = nil,
                               writeAndValidate: (URL) throws -> Void) throws -> URL {
        try Task.checkCancellation()
        let directory = destination ?? input.deletingLastPathComponent()
        guard directory.isFileURL, !fileExtension.isEmpty,
              fileExtension.utf8.count <= 16, fileExtension.utf8.allSatisfy({ (97...122).contains($0) || (48...57).contains($0) }),
              !directory.path.contains("\0"), directory.host.map({ $0.isEmpty || $0 == "localhost" }) ?? true
        else { throw ConversionError.delivery(EINVAL) }
        let base = baseName ?? input.deletingPathExtension().lastPathComponent
        guard !base.isEmpty, !base.contains("/"), !base.contains("\0"), base != ".", base != ".." else {
            throw ConversionError.delivery(EINVAL)
        }
        var folder = stat()
        guard lstat(directory.path, &folder) == 0 else { throw ConversionError.delivery(errno) }
        guard folder.st_mode & S_IFMT == S_IFDIR else { throw ConversionError.delivery(ENOTDIR) }
        let scratch = directory.appendingPathComponent(".morph-\(UUID().uuidString)", isDirectory: true)
        guard mkdir(scratch.path, 0o700) == 0 else { throw ConversionError.delivery(errno) }
        defer { try? FileManager.default.removeItem(at: scratch) }
        let staged = scratch.appendingPathComponent("render." + fileExtension)
        try writeAndValidate(staged)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: staged.path)
        for index in 1...10_000 {
            try Task.checkCancellation()
            let suffix = (index == 1 ? "" : " (\(index))") + "." + fileExtension
            var stem = base
            while stem.utf8.count + suffix.utf8.count > 255 { stem.removeLast() }
            let url = directory.appendingPathComponent((stem.isEmpty ? "Morph" : stem) + suffix)
            if let willPublish {
                var existing = stat()
                if lstat(url.path, &existing) == 0 { continue }
                try willPublish(staged, url)
                try Task.checkCancellation()
            }
            if renamex_np(staged.path, url.path, UInt32(RENAME_EXCL)) == 0 { return url }
            let failure = errno
            guard failure == EEXIST else { throw ConversionError.delivery(failure) }
        }
        throw ConversionError.delivery(EEXIST)
    }
}
