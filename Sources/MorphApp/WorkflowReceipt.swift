import Darwin
import Foundation

/// Only the currently publishing file needs a receipt. Rename preserves its identity on the same volume.
struct WorkflowReceipt: Codable, Sendable {
    let job: UUID
    let index: Int
    let output: URL
    private let identity: FileIdentity

    static func url(for store: URL) -> URL {
        store.deletingPathExtension().appendingPathExtension("delivery.json")
    }

    init(job: UUID, index: Int, staged: URL, output: URL) throws {
        self.job = job
        self.index = index
        self.output = output
        identity = try FileIdentity(staged)
    }

    func write(to file: URL) throws {
        try JSONEncoder().encode(self).write(to: file, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }

    static func read(_ file: URL) -> Self? {
        guard let bytes = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(Self.self, from: bytes)
    }

    var wasDelivered: Bool { (try? FileIdentity(output)) == identity }
}

private struct FileIdentity: Codable, Sendable, Equatable {
    let device: Int32
    let inode: UInt64
    let size: Int64
    let born: Int
    let bornNanoseconds: Int
    let modified: Int
    let modifiedNanoseconds: Int

    init(_ file: URL) throws {
        var info = stat()
        guard lstat(file.path, &info) == 0, info.st_mode & S_IFMT == S_IFREG else {
            throw CocoaError(.fileReadUnknown)
        }
        device = info.st_dev
        inode = info.st_ino
        size = info.st_size
        born = info.st_birthtimespec.tv_sec
        bornNanoseconds = info.st_birthtimespec.tv_nsec
        modified = info.st_mtimespec.tv_sec
        modifiedNanoseconds = info.st_mtimespec.tv_nsec
    }
}
