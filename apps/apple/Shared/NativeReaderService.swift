import Foundation
import InfoMatrixCore

public actor NativeReaderService: ReaderService {
    private let dbPath: String?

    public init(dbPath: String? = nil) {
        self.dbPath = dbPath
    }

    private struct FFIEnvelope<T: Decodable>: Decodable {
        let ok: Bool
        let data: T?
        let error: String?
    }

    private struct DefaultDBPathPayload: Decodable {
        let dbPath: String

        enum CodingKeys: String, CodingKey {
            case dbPath = "db_path"
        }
    }

    struct AddSubscriptionPayload: Decodable, Sendable {
        let feedId: String

        enum CodingKeys: String, CodingKey {
            case feedId = "feed_id"
        }
    }

    private func callFFI<T: Decodable & Sendable>(
        _ ffiFunc: @escaping @Sendable (UnsafePointer<CChar>?) -> UnsafeMutablePointer<CChar>?,
        payload: [String: Any?]? = nil
    ) async throws -> T {
        var fullPayload = payload ?? [:]
        if let dbPath { fullPayload["db_path"] = dbPath }
        let data = try JSONSerialization.data(withJSONObject: fullPayload.compactMapValues { $0 })
        guard let json = String(data: data, encoding: .utf8) else { throw NSError(domain: "InfoMatrix", code: -3, userInfo: [NSLocalizedDescriptionKey: "Unable to encode the core request"]) }
        // Suspend the service actor while Rust runs. Cached reads can proceed during a slow fetch.
        return try await Task.detached(priority: .userInitiated) {
            try Self.decodeResponse(json.withCString(ffiFunc))
        }.value
    }

    private func callFFINoInput<T: Decodable & Sendable>(
        _ ffiFunc: @escaping @Sendable () -> UnsafeMutablePointer<CChar>?
    ) async throws -> T {
        try await Task.detached(priority: .userInitiated) { try Self.decodeResponse(ffiFunc()) }.value
    }

    private nonisolated static func decodeResponse<T: Decodable>(_ pointer: UnsafeMutablePointer<CChar>?) throws -> T {
        guard let pointer else { throw NSError(domain: "InfoMatrix", code: -1, userInfo: [NSLocalizedDescriptionKey: "The core returned no response"]) }
        defer { infomatrix_core_free_string(pointer) }
        let data = Data(String(cString: pointer).utf8)
        let envelope = try JSONDecoder().decode(FFIEnvelope<T>.self, from: data)
        guard envelope.ok, let value = envelope.data else {
            throw NSError(domain: "InfoMatrix", code: -2, userInfo: [NSLocalizedDescriptionKey: envelope.error ?? "The core operation failed"])
        }
        return value
    }

    public static func defaultDBPath() -> String? {
        if let override = ProcessInfo.processInfo.environment["INFOMATRIX_DB_PATH"],
           !override.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return override
        }

        #if os(iOS)
        let legacy = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".infomatrix/infomatrix.db")
        if FileManager.default.fileExists(atPath: legacy.path) { return legacy.path }
        if let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            return directory.appendingPathComponent("InfoMatrix/infomatrix.db").path
        }
        #endif
        guard let resultPtr = infomatrix_core_default_db_path_json() else {
            return nil
        }
        defer { infomatrix_core_free_string(resultPtr) }
        
        let resultString = String(cString: resultPtr)
        guard let resultData = resultString.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(FFIEnvelope<DefaultDBPathPayload>.self, from: resultData),
              envelope.ok,
              let dbPath = envelope.data?.dbPath else {
            return nil
        }
        return dbPath
    }

    public func updateNote(itemID: String, title: String, contentText: String) async throws -> ArticleDetail {
        try await callFFI(infomatrix_core_update_note_json, payload: ["item_id": itemID, "title": title, "content_text": contentText])
    }
    public func deleteEntry(itemID: String) async throws {
        let _: EmptyResponse = try await callFFI(infomatrix_core_delete_entry_json, payload: ["item_id": itemID])
    }

    public func listFeeds() async throws -> [Feed] {
        return try await callFFI(infomatrix_core_list_feeds_json)
    }

    public func listItems(feedID: String, limit: Int, searchQuery: String?) async throws -> [ArticleItem] {
        return try await callFFI(
            infomatrix_core_list_entries_json,
            payload: Self.listItemsPayload(feedID: feedID, limit: limit, searchQuery: searchQuery)
        )
    }

    public func listAllItems(
        limit: Int,
        searchQuery: String?,
        filter: String,
        kind: String? = nil
    ) async throws -> [ArticleItem] {
        var payload: [String: Any?] = [
            "limit": limit,
            "q": searchQuery,
            "filter": filter
        ]
        if let kind {
            payload["kind"] = kind
        }
        return try await callFFI(infomatrix_core_list_entries_json, payload: payload)
    }

    public func itemCounts() async throws -> ItemScopeCounts {
        return try await callFFI(infomatrix_core_item_counts_json)
    }

    public func listGroups() async throws -> [FeedGroup] {
        return try await callFFI(infomatrix_core_list_groups_json)
    }

    public func createGroup(name: String) async throws -> FeedGroup {
        return try await callFFI(infomatrix_core_create_group_json, payload: ["name": name])
    }

    public func itemDetail(itemID: String) async throws -> ArticleDetail {
        return try await callFFI(
            infomatrix_core_get_entry_json,
            payload: Self.itemDetailPayload(itemID: itemID)
        )
    }

    public func discoverSite(siteURL: String) async throws -> DiscoverSiteResponse {
        return try await callFFI(infomatrix_core_discover_site_json, payload: ["site_url": siteURL])
    }

    public func subscribe(inputURL: String) async throws -> SubscriptionResult {
        return try await callFFI(infomatrix_core_subscribe_input_json, payload: ["input_url": inputURL])
    }

    public func createEntry(
        title: String,
        kind: String?,
        sourceKind: String?,
        sourceID: String?,
        sourceURL: String?,
        sourceTitle: String?,
        canonicalURL: String?,
        summary: String?,
        contentHTML: String?,
        contentText: String?
    ) async throws -> ArticleDetail {
        return try await callFFI(infomatrix_core_create_entry_json, payload: [
            "title": title,
            "kind": kind,
            "source_kind": sourceKind,
            "source_id": sourceID,
            "source_url": sourceURL,
            "source_title": sourceTitle,
            "canonical_url": canonicalURL,
            "summary": summary,
            "content_html": contentHTML,
            "content_text": contentText
        ])
    }

    public func fetchFullText(itemID: String) async throws -> ArticleDetail {
        _ = try await callFFI(
            infomatrix_core_fetch_fulltext_json,
            payload: Self.fetchFullTextPayload(itemID: itemID)
        ) as EmptyResponse
        return try await itemDetail(itemID: itemID)
    }

    public func importOPML(opmlXML: String) async throws -> OPMLImportResult {
        return try await callFFI(infomatrix_core_import_opml_json, payload: ["opml_xml": opmlXML])
    }

    public func exportOPML() async throws -> OPMLExportResult {
        return try await callFFI(infomatrix_core_export_opml_json)
    }

    public func exportLibraryBackup() async throws -> LibraryBackupExport {
        try await callFFI(infomatrix_core_export_backup_json)
    }

    public func previewLibraryBackup(archiveJSON: String) async throws -> LibraryBackupSummary {
        try await callFFI(infomatrix_core_preview_backup_json, payload: ["archive_json": archiveJSON])
    }

    public func restoreLibraryBackup(archiveJSON: String) async throws -> LibraryBackupSummary {
        try await callFFI(infomatrix_core_restore_backup_json, payload: ["archive_json": archiveJSON])
    }

    public func refreshDueFeeds(limit: Int) async throws -> RefreshDueResult {
        return try await callFFI(infomatrix_core_refresh_due_json, payload: ["limit": limit])
    }

    public func getGlobalNotificationSettings() async throws -> GlobalNotificationSettings {
        return try await callFFI(infomatrix_core_get_global_notification_settings_json)
    }

    public func updateGlobalNotificationSettings(_ settings: GlobalNotificationSettings) async throws -> GlobalNotificationSettings {
        return try await callFFI(
            infomatrix_core_update_global_notification_settings_json,
            payload: try Self.notificationSettingsPayload(settings)
        )
    }

    public func getFeedNotificationSettings(feedID: String) async throws -> NotificationSettings {
        return try await callFFI(infomatrix_core_get_feed_notification_settings_json, payload: ["feed_id": feedID])
    }

    public func updateFeedNotificationSettings(feedID: String, settings: NotificationSettings) async throws -> NotificationSettings {
        return try await callFFI(
            infomatrix_core_update_feed_notification_settings_json,
            payload: try Self.notificationSettingsPayload(settings, extraFields: ["feed_id": feedID])
        )
    }

    public func getFeedRefreshSettings(feedID: String) async throws -> RefreshSettings {
        return try await callFFI(
            infomatrix_core_get_feed_refresh_settings_json,
            payload: ["feed_id": feedID]
        )
    }

    public func updateFeedRefreshSettings(
        feedID: String,
        settings: RefreshSettings
    ) async throws -> RefreshSettings {
        return try await callFFI(
            infomatrix_core_update_feed_refresh_settings_json,
            payload: [
                "feed_id": feedID,
                "settings": [
                    "enabled": settings.enabled,
                    "interval_minutes": settings.intervalMinutes,
                ],
            ]
        )
    }

    public func deleteFeedRefreshSettings(feedID: String) async throws -> RefreshSettings {
        return try await callFFI(
            infomatrix_core_delete_feed_refresh_settings_json,
            payload: ["feed_id": feedID]
        )
    }

    public func getGroupRefreshSettings(groupID: String) async throws -> RefreshSettings {
        return try await callFFI(
            infomatrix_core_get_group_refresh_settings_json,
            payload: ["group_id": groupID]
        )
    }

    public func updateGroupRefreshSettings(
        groupID: String,
        settings: RefreshSettings
    ) async throws -> RefreshSettings {
        return try await callFFI(
            infomatrix_core_update_group_refresh_settings_json,
            payload: [
                "group_id": groupID,
                "settings": [
                    "enabled": settings.enabled,
                    "interval_minutes": settings.intervalMinutes,
                ],
            ]
        )
    }

    public func deleteGroupRefreshSettings(groupID: String) async throws -> RefreshSettings {
        return try await callFFI(
            infomatrix_core_delete_group_refresh_settings_json,
            payload: ["group_id": groupID]
        )
    }

    public func listPendingNotificationEvents(limit: Int) async throws -> [NotificationEvent] {
        return try await callFFI(infomatrix_core_list_pending_notification_events_json, payload: ["limit": limit])
    }

    public func acknowledgeNotificationEvents(eventIDs: [String]) async throws -> Int {
        struct AckResponse: Decodable { let acknowledged: Int }
        let res: AckResponse = try await callFFI(infomatrix_core_ack_notification_events_json, payload: ["event_ids": eventIDs])
        return res.acknowledged
    }

    public func addSubscription(feedURL: String, title: String?) async throws -> String {
        let res: AddSubscriptionPayload = try await callFFI(infomatrix_core_add_subscription_json, payload: ["feed_url": feedURL, "title": title])
        return res.feedId
    }

    public func updateFeed(feedID: String, title: String?, autoFullText: Bool?) async throws {
        var payload: [String: Any?] = ["feed_id": feedID, "title": title]
        if let autoFullText {
            payload["auto_full_text"] = autoFullText
        }
        _ = try await callFFI(infomatrix_core_update_feed_json, payload: payload) as EmptyResponse
    }

    public func updateFeedGroup(feedID: String, groupID: String?) async throws {
        _ = try await callFFI(infomatrix_core_update_feed_group_json, payload: ["feed_id": feedID, "group_id": groupID]) as EmptyResponse
    }

    public func deleteFeed(feedID: String) async throws {
        _ = try await callFFI(infomatrix_core_delete_feed_json, payload: ["feed_id": feedID]) as EmptyResponse
    }

    public func refresh(feedID: String) async throws {
        _ = try await callFFI(infomatrix_core_refresh_feed_json, payload: ["feed_id": feedID]) as EmptyResponse
    }

    public func patchItemState(
        itemID: String,
        isRead: Bool?,
        isStarred: Bool?,
        isSavedForLater: Bool?,
        isArchived: Bool?
    ) async throws {
        _ = try await callFFI(
            infomatrix_core_patch_item_state_json,
            payload: Self.patchItemStatePayload(
                itemID: itemID,
                isRead: isRead,
                isStarred: isStarred,
                isSavedForLater: isSavedForLater,
                isArchived: isArchived
            )
        ) as EmptyResponse
    }

    public func getCoreMeta() async throws -> CoreMeta {
        return try await callFFINoInput(infomatrix_core_meta_json)
    }

    public func listPendingSyncEvents(limit: Int) async throws -> [SyncEvent] {
        return try await callFFI(infomatrix_core_list_sync_events_json, payload: ["limit": limit])
    }

    public func acknowledgeSyncEvents(eventIDs: [String]) async throws -> Int {
        struct AckResponse: Decodable { let acknowledged: Int }
        let res: AckResponse = try await callFFI(infomatrix_core_ack_sync_events_json, payload: ["event_ids": eventIDs])
        return res.acknowledged
    }

    public func applySyncEvents(_ events: [SyncEvent]) async throws -> Int {
        struct ApplyResponse: Decodable { let applied: Int }
        let res: ApplyResponse = try await callFFI(
            infomatrix_core_apply_sync_events_json,
            payload: ["events": try JSONSerialization.jsonObject(with: JSONEncoder().encode(events))]
        )
        return res.applied
    }

    private struct EmptyResponse: Decodable, Sendable {}
}

extension NativeReaderService {
    static func listItemsPayload(feedID: String, limit: Int, searchQuery: String?) -> [String: Any?] {
        [
            "feed_id": feedID,
            "limit": limit,
            "q": searchQuery
        ]
    }

    static func itemDetailPayload(itemID: String) -> [String: Any?] {
        [
            "item_id": itemID
        ]
    }

    static func fetchFullTextPayload(itemID: String) -> [String: Any?] {
        [
            "item_id": itemID
        ]
    }

    static func patchItemStatePayload(
        itemID: String,
        isRead: Bool?,
        isStarred: Bool?,
        isSavedForLater: Bool?,
        isArchived: Bool?
    ) -> [String: Any?] {
        var payload: [String: Any?] = [
            "item_id": itemID
        ]
        if let isRead {
            payload["is_read"] = isRead
        }
        if let isStarred {
            payload["is_starred"] = isStarred
        }
        if let isSavedForLater {
            payload["is_saved_for_later"] = isSavedForLater
        }
        if let isArchived {
            payload["is_archived"] = isArchived
        }
        return payload
    }

    static func notificationSettingsPayload<T: Encodable>(
        _ settings: T,
        extraFields: [String: Any?] = [:]
    ) throws -> [String: Any?] {
        let jsonData = try JSONEncoder().encode(settings)
        let settingsObject = try JSONSerialization.jsonObject(with: jsonData)
        var payload = extraFields
        payload["settings"] = settingsObject
        return payload
    }
}
