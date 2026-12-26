import Foundation
import XCTest
@testable import InfoMatrixShell

final class NativeIntegrationTests: XCTestCase {
    func testPortableBackupRoundtripAndOverwriteRejection() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = NativeReaderService(dbPath: directory.appendingPathComponent("source.sqlite").path)
        let target = NativeReaderService(dbPath: directory.appendingPathComponent("target.sqlite").path)
        let note = try await source.createEntry(title: "备份随想", kind: "note", sourceKind: "manual", sourceID: nil, sourceURL: nil, sourceTitle: nil, canonicalURL: nil, summary: nil, contentHTML: nil, contentText: "本地积累\n  保留缩进")
        try await source.patchItemState(itemID: note.id, isRead: nil, isStarred: true, isSavedForLater: true, isArchived: nil)
        _ = try await source.createGroup(name: "工程资料")
        let backup = try await source.exportLibraryBackup()
        let preview = try await target.previewLibraryBackup(archiveJSON: backup.archiveJSON)
        XCTAssertEqual(preview.entries, 1)
        XCTAssertEqual(preview.groups, 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.appendingPathComponent("target.sqlite").path))
        let restored = try await target.restoreLibraryBackup(archiveJSON: backup.archiveJSON)
        XCTAssertEqual(restored.entries, 1)
        XCTAssertEqual(restored.groups, 1)
        let detail = try await target.itemDetail(itemID: note.id)
        XCTAssertEqual(detail.contentText, "本地积累\n  保留缩进")
        XCTAssertTrue(detail.isStarred && detail.isSavedForLater)
        let results = try await target.listAllItems(limit: 20, searchQuery: "积累", filter: "all", kind: "note")
        XCTAssertEqual(results.count, 1)
        do {
            _ = try await target.restoreLibraryBackup(archiveJSON: backup.archiveJSON)
            XCTFail("Restoring into an existing library must fail")
        } catch { XCTAssertTrue(error.localizedDescription.contains("empty library")) }
        let unchanged = try await target.itemDetail(itemID: note.id)
        XCTAssertEqual(unchanged.contentText, detail.contentText)
    }
    func testRealNativeNotesAndSyncReplay() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = NativeReaderService(dbPath: directory.appendingPathComponent("source.sqlite").path)
        let target = NativeReaderService(dbPath: directory.appendingPathComponent("target.sqlite").path)
        let note = try await source.createEntry(title: "A note", kind: "note", sourceKind: "manual", sourceID: nil, sourceURL: nil, sourceTitle: nil, canonicalURL: nil, summary: nil, contentHTML: nil, contentText: "First draft")
        try await source.patchItemState(itemID: note.id, isRead: nil, isStarred: true, isSavedForLater: nil, isArchived: nil)
        let edited = try await source.updateNote(itemID: note.id, title: "本地资料", contentText: "保存笔记\n  Keep indentation")
        XCTAssertTrue(edited.isStarred)
        XCTAssertEqual(edited.contentText, "保存笔记\n  Keep indentation")
        let events = try await source.listPendingSyncEvents(limit: 100)
        let applied = try await target.applySyncEvents(events)
        XCTAssertGreaterThan(applied, 0)
        let replayed = try await target.applySyncEvents(events)
        XCTAssertEqual(replayed, 0)
        let copied = try await target.itemDetail(itemID: note.id)
        XCTAssertEqual(copied.contentText, edited.contentText)
        XCTAssertTrue(copied.isStarred)
        let results = try await target.listAllItems(limit: 20, searchQuery: "笔记", filter: "all", kind: "note")
        XCTAssertEqual(results.count, 1)
        try await source.deleteEntry(itemID: note.id)
        _ = try await target.applySyncEvents(source.listPendingSyncEvents(limit: 100))
        let remaining = try await target.listAllItems(limit: 20, searchQuery: nil, filter: "all", kind: "note")
        XCTAssertTrue(remaining.isEmpty)
    }

    func testReaderBlocksExternalResourcesUntilExplicitlyEnabled() {
        let blocked = htmlTemplate("<img src=\"https://example.com/tracker\">")
        XCTAssertTrue(blocked.contains("default-src 'none'"))
        XCTAssertTrue(blocked.contains("img-src data:;"))
        let enabled = htmlTemplate("<p>Content</p>", allowRemoteImages: true)
        XCTAssertTrue(enabled.contains("img-src data: https: http:;"))
        XCTAssertTrue(enabled.contains("frame-src 'none'"))
    }
}
