import Darwin
import Foundation
import ConversionCore

enum JobStatus: String, Codable {
    case queued, running, cancelling, completed, failed, cancelled, interrupted

    var isPending: Bool { self == .queued || self == .running || self == .cancelling }
    var canRetry: Bool { self == .failed || self == .cancelled || self == .interrupted }
}

struct WorkflowJob: Identifiable, Codable {
    var id = UUID()
    var created = Date()
    let inputs: [URL]
    let format: OutputFormat
    let directory: URL?
    let jpegQuality: Double
    let options: ContentOptions
    var media: MediaRecipe?
    var outputCount: Int { media?.outputCount(for: inputs) ?? inputs.count }
    var status: JobStatus = .queued
    // Published outputs form a prefix of the recipe’s output plan.
    var outputs: [URL] = []
    var message = ""
    var finished: Date?
}

struct ConversionPreset: Identifiable, Codable {
    var id = UUID()
    let name: String
    let format: OutputFormat
    let directory: URL?
    let jpegQuality: Double
    let options: ContentOptions
    var media: MediaRecipe?
}

enum RingScope: String, CaseIterable, Codable {
    case images = "Images", pdfs = "PDFs", documents = "Documents", mixed = "Mixed files"
}

struct WorkflowStore: Codable {
    var jobs: [WorkflowJob] = []
    var paused = false
    var favorites: [OutputFormat] = []
    var presets: [ConversionPreset] = []
    var ringPins: [String: [UUID]]?
    var directory: URL?
    var jpegQuality = 0.9
    var contentOptions = ContentOptions()

    static var applicationURL: URL {
        URL.applicationSupportDirectory.appending(path: "Morph/workflow-v1.json")
    }

    static func load(_ url: URL) throws -> Self {
        do {
            return try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return Self()
        }
    }

    func save(to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(self).write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}

/// Two development copies may be launched in the same login session. Only the lease owner journals jobs.
final class WorkflowLease {
    private let descriptor: Int32

    init(for store: URL) throws {
        try FileManager.default.createDirectory(at: store.deletingLastPathComponent(), withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let path = store.deletingPathExtension().appendingPathExtension("lock").path
        let fd = open(path, O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw CocoaError(.fileWriteNoPermission) }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            close(fd)
            throw CocoaError(.fileLocking)
        }
        descriptor = fd
    }

    deinit { close(descriptor) }
}
