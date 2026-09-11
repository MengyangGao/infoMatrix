import Foundation
import XCTest
@testable import InfoMatrixShell

final class NativeIntegrationTests: XCTestCase {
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
