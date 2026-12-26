import Foundation

public struct LibraryBackupExport: Decodable, Sendable {
    public let archiveJSON: String
    enum CodingKeys: String, CodingKey { case archiveJSON = "archive_json" }
}

public struct LibraryBackupSummary: Decodable, Sendable {
    public let feeds: Int
    public let entries: Int
    public let groups: Int
}

public extension ReaderService {
    var supportsLibraryBackup: Bool { false }
    func exportLibraryBackup() async throws -> LibraryBackupExport {
        throw CocoaError(.featureUnsupported)
    }
    func previewLibraryBackup(archiveJSON: String) async throws -> LibraryBackupSummary {
        throw CocoaError(.featureUnsupported)
    }
    func restoreLibraryBackup(archiveJSON: String) async throws -> LibraryBackupSummary {
        throw CocoaError(.featureUnsupported)
    }
}

extension NativeReaderService {
    public nonisolated var supportsLibraryBackup: Bool { true }
}
