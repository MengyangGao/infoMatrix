import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:path_provider/path_provider.dart';

import 'models.dart';
import 'reader_backend.dart';

part 'ffi_bindings.dart';
part 'ffi_worker.dart';

typedef _NativeNoInput = Pointer<Utf8> Function();
typedef _DartNoInput = Pointer<Utf8> Function();

typedef _NativeJsonInput = Pointer<Utf8> Function(Pointer<Utf8>);
typedef _DartJsonInput = Pointer<Utf8> Function(Pointer<Utf8>);

typedef _NativeFreeString = Void Function(Pointer<Utf8>);
typedef _DartFreeString = void Function(Pointer<Utf8>);

class FfiReaderBackend implements ReaderBackend {
  FfiReaderBackend({String? dbPath, String? explicitLibPath})
      : _bindings = _FfiWorker(explicitLibPath),
        _networkBindings = _FfiWorker(explicitLibPath),
        _dbPath = dbPath;

  final _FfiWorker _bindings;
  final _FfiWorker _networkBindings;
  Future<String>? _dbPathTask;
  String? _dbPath;

  @override
  Future<String> exportLibraryBackup() async {
    final data = await _callWithDb('infomatrix_core_export_backup_json', {});
    return data['archive_json'] as String;
  }

  @override
  Future<LibraryBackupSummary> previewLibraryBackup(String archive) async {
    final data = await _callWithDb(
        'infomatrix_core_preview_backup_json', {'archive_json': archive});
    return LibraryBackupSummary.fromJson(data);
  }

  @override
  Future<LibraryBackupSummary> restoreLibraryBackup(String archive) async {
    final data = await _callWithDb(
        'infomatrix_core_restore_backup_json', {'archive_json': archive});
    return LibraryBackupSummary.fromJson(data);
  }

  @override
  Future<ItemModel> updateNote(
      String itemId, String title, String contentText) async {
    final data = await _callWithDb('infomatrix_core_update_note_json',
        {'item_id': itemId, 'title': title, 'content_text': contentText});
    return ItemModel.fromJson(data);
  }

  @override
  Future<void> deleteEntry(String itemId) async {
    await _callWithDb('infomatrix_core_delete_entry_json', {'item_id': itemId});
  }

  @override
  Future<CoreHealth> health() async {
    final Map<String, dynamic> data =
        await _bindings.callNoInput('infomatrix_core_health_json');
    return CoreHealth.fromJson(data);
  }

  @override
  Future<String> defaultDbPath() => _dbPathTask ??= _resolveDbPath();

  Future<String> _resolveDbPath() async {
    final override = _dbPath ?? Platform.environment['INFOMATRIX_DB_PATH'];
    if (override != null && override.trim().isNotEmpty) return override;
    if (Platform.isAndroid) {
      final directory = await getApplicationSupportDirectory();
      return '${directory.path}/infomatrix.db';
    }
    final data =
        await _bindings.callNoInput('infomatrix_core_default_db_path_json');
    return data['db_path'] as String;
  }

  @override
  Future<void> close() async {
    await Future.wait([_bindings.close(), _networkBindings.close()]);
  }

  @override
  Future<List<FeedModel>> listFeeds() async {
    final Map<String, dynamic> data = await _callWithDb(
      'infomatrix_core_list_feeds_json',
      <String, dynamic>{},
    );

    final List<dynamic> rows = data._listValue;
    return rows
        .whereType<Map<String, dynamic>>()
        .map(FeedModel.fromJson)
        .toList(growable: false);
  }

  @override
  Future<List<FeedGroupModel>> listGroups() async {
    final Map<String, dynamic> data = await _callWithDb(
      'infomatrix_core_list_groups_json',
      <String, dynamic>{},
    );

    final List<dynamic> rows = data._listValue;
    return rows
        .whereType<Map<String, dynamic>>()
        .map(FeedGroupModel.fromJson)
        .toList(growable: false);
  }

  @override
  Future<FeedGroupModel> createGroup(String name) async {
    final Map<String, dynamic> data = await _callWithDb(
      'infomatrix_core_create_group_json',
      <String, dynamic>{'name': name},
    );
    return FeedGroupModel.fromJson(data);
  }

  @override
  Future<void> updateFeed(
    String feedId, {
    String? title,
    bool? autoFullText,
  }) async {
    final payload = <String, dynamic>{'feed_id': feedId, 'title': title};
    if (autoFullText != null) {
      payload['auto_full_text'] = autoFullText;
    }
    await _callWithDb(
      'infomatrix_core_update_feed_json',
      payload,
    );
  }

  @override
  Future<void> updateFeedGroup(
    String feedId, {
    String? groupId,
  }) async {
    await _callWithDb(
      'infomatrix_core_update_feed_group_json',
      <String, dynamic>{'feed_id': feedId, 'group_id': groupId},
    );
  }

  @override
  Future<void> deleteFeed(String feedId) async {
    await _callWithDb(
      'infomatrix_core_delete_feed_json',
      <String, dynamic>{'feed_id': feedId},
    );
  }

  @override
  Future<List<ItemModel>> listItems(
    String feedId, {
    int limit = 100,
    String? searchQuery,
  }) async {
    final Map<String, dynamic> data = await _callWithDb(
      'infomatrix_core_list_entries_json',
      <String, dynamic>{
        'feed_id': feedId,
        'filter': 'all',
        'limit': limit,
        'q': searchQuery,
      },
    );

    final List<dynamic> rows = data._listValue;
    return rows
        .whereType<Map<String, dynamic>>()
        .map(ItemModel.fromJson)
        .toList(growable: false);
  }

  @override
  Future<List<ItemModel>> listAllItems({
    int limit = 200,
    String? searchQuery,
    String filter = 'all',
    String? kind,
  }) async {
    final Map<String, dynamic> data = await _callWithDb(
      'infomatrix_core_list_entries_json',
      <String, dynamic>{
        'filter': filter,
        'limit': limit,
        'q': searchQuery,
        if (kind != null) 'kind': kind,
      },
    );

    final List<dynamic> rows = data._listValue;
    return rows
        .whereType<Map<String, dynamic>>()
        .map(ItemModel.fromJson)
        .toList(growable: false);
  }

  @override
  Future<ItemScopeCounts> itemCounts() async {
    final Map<String, dynamic> data = await _callWithDb(
      'infomatrix_core_item_counts_json',
      <String, dynamic>{},
    );
    return ItemScopeCounts.fromJson(data);
  }

  @override
  Future<String> addSubscription(String feedUrl, {String? title}) async {
    final Map<String, dynamic> data = await _callWithDb(
      'infomatrix_core_add_subscription_json',
      <String, dynamic>{'feed_url': feedUrl, 'title': title},
    );
    final feedId = data['feed_id'] as String?;
    if (feedId == null || feedId.isEmpty) {
      throw ReaderBackendException('add subscription returned no feed_id');
    }
    return feedId;
  }

  @override
  Future<SubscriptionResultModel> subscribeInput(String inputUrl) async {
    final Map<String, dynamic> data = await _callWithDb(
      'infomatrix_core_subscribe_input_json',
      <String, dynamic>{'input_url': inputUrl},
    );
    return SubscriptionResultModel.fromJson(data);
  }

  @override
  Future<DiscoverResult> discoverSite(String siteUrl) async {
    final Map<String, dynamic> data = await _callWithDb(
      'infomatrix_core_discover_site_json',
      <String, dynamic>{'site_url': siteUrl},
    );
    return DiscoverResult.fromJson(data);
  }

  @override
  Future<ItemModel> itemDetail(String itemID) async {
    final Map<String, dynamic> data = await _callWithDb(
      'infomatrix_core_get_entry_json',
      <String, dynamic>{'item_id': itemID},
    );
    return ItemModel.fromJson(data);
  }

  @override
  Future<ItemModel> createEntry({
    String? id,
    required String title,
    String? kind,
    String? sourceKind,
    String? sourceID,
    String? sourceURL,
    String? sourceTitle,
    String? canonicalURL,
    String? summary,
    String? contentHTML,
    String? contentText,
    String? rawHash,
  }) async {
    final Map<String, dynamic> data = await _callWithDb(
      'infomatrix_core_create_entry_json',
      <String, dynamic>{
        'id': id,
        'title': title,
        'kind': kind,
        'source_kind': sourceKind,
        'source_id': sourceID,
        'source_url': sourceURL,
        'source_title': sourceTitle,
        'canonical_url': canonicalURL,
        'summary': summary,
        'content_html': contentHTML,
        'content_text': contentText,
        'raw_hash': rawHash,
      },
    );
    return ItemModel.fromJson(data);
  }

  @override
  Future<ItemModel> fetchFullText(String itemID) async {
    final Map<String, dynamic> data = await _callWithDb(
      'infomatrix_core_fetch_fulltext_json',
      <String, dynamic>{'item_id': itemID},
    );
    final item = await itemDetail(itemID);
    return item.copyWith(
      contentText: data['content_text'] as String? ?? item.contentText,
    );
  }

  @override
  Future<OpmlImportResult> importOpml(String opmlXml) async {
    final Map<String, dynamic> data = await _callWithDb(
      'infomatrix_core_import_opml_json',
      <String, dynamic>{'opml_xml': opmlXml},
    );
    return OpmlImportResult.fromJson(data);
  }

  @override
  Future<OpmlExportResult> exportOpml() async {
    final Map<String, dynamic> data = await _callWithDb(
      'infomatrix_core_export_opml_json',
      <String, dynamic>{},
    );
    return OpmlExportResult.fromJson(data);
  }

  @override
  Future<RefreshResult> refreshFeed(String feedId) async {
    final Map<String, dynamic> data = await _callWithDb(
      'infomatrix_core_refresh_feed_json',
      <String, dynamic>{'feed_id': feedId},
    );
    return RefreshResult.fromJson(data);
  }

  @override
  Future<RefreshDueResult> refreshDueFeeds({int limit = 20}) async {
    final Map<String, dynamic> data = await _callWithDb(
      'infomatrix_core_refresh_due_json',
      <String, dynamic>{'limit': limit},
    );
    return RefreshDueResult.fromJson(data);
  }

  @override
  Future<GlobalNotificationSettings> globalNotificationSettings() async {
    final Map<String, dynamic> data = await _callWithDb(
      'infomatrix_core_get_global_notification_settings_json',
      <String, dynamic>{},
    );
    return GlobalNotificationSettings.fromJson(data);
  }

  @override
  Future<GlobalNotificationSettings> updateGlobalNotificationSettings(
    GlobalNotificationSettings settings,
  ) async {
    final Map<String, dynamic> data = await _callWithDb(
      'infomatrix_core_update_global_notification_settings_json',
      <String, dynamic>{'settings': settings.toJson()},
    );
    return GlobalNotificationSettings.fromJson(data);
  }

  @override
  Future<NotificationSettings> feedNotificationSettings(String feedId) async {
    final Map<String, dynamic> data = await _callWithDb(
      'infomatrix_core_get_feed_notification_settings_json',
      <String, dynamic>{'feed_id': feedId},
    );
    return NotificationSettings.fromJson(data);
  }

  @override
  Future<NotificationSettings> updateFeedNotificationSettings(
    String feedId,
    NotificationSettings settings,
  ) async {
    final Map<String, dynamic> data = await _callWithDb(
      'infomatrix_core_update_feed_notification_settings_json',
      <String, dynamic>{'feed_id': feedId, 'settings': settings.toJson()},
    );
    return NotificationSettings.fromJson(data);
  }

  @override
  Future<RefreshSettings> feedRefreshSettings(String feedId) async {
    final Map<String, dynamic> data = await _callWithDb(
      'infomatrix_core_get_feed_refresh_settings_json',
      <String, dynamic>{'feed_id': feedId},
    );
    return RefreshSettings.fromJson(data);
  }

  @override
  Future<RefreshSettings> updateFeedRefreshSettings(
    String feedId,
    RefreshSettings settings,
  ) async {
    final Map<String, dynamic> data = await _callWithDb(
      'infomatrix_core_update_feed_refresh_settings_json',
      <String, dynamic>{
        'feed_id': feedId,
        'settings': settings.toJson(),
      },
    );
    return RefreshSettings.fromJson(data);
  }

  @override
  Future<RefreshSettings> deleteFeedRefreshSettings(String feedId) async {
    final Map<String, dynamic> data = await _callWithDb(
      'infomatrix_core_delete_feed_refresh_settings_json',
      <String, dynamic>{'feed_id': feedId},
    );
    return RefreshSettings.fromJson(data);
  }

  @override
  Future<RefreshSettings> groupRefreshSettings(String groupId) async {
    final Map<String, dynamic> data = await _callWithDb(
      'infomatrix_core_get_group_refresh_settings_json',
      <String, dynamic>{'group_id': groupId},
    );
    return RefreshSettings.fromJson(data);
  }

  @override
  Future<RefreshSettings> updateGroupRefreshSettings(
    String groupId,
    RefreshSettings settings,
  ) async {
    final Map<String, dynamic> data = await _callWithDb(
      'infomatrix_core_update_group_refresh_settings_json',
      <String, dynamic>{
        'group_id': groupId,
        'settings': settings.toJson(),
      },
    );
    return RefreshSettings.fromJson(data);
  }

  @override
  Future<RefreshSettings> deleteGroupRefreshSettings(String groupId) async {
    final Map<String, dynamic> data = await _callWithDb(
      'infomatrix_core_delete_group_refresh_settings_json',
      <String, dynamic>{'group_id': groupId},
    );
    return RefreshSettings.fromJson(data);
  }

  @override
  Future<List<NotificationEventModel>> listPendingNotificationEvents({
    int limit = 50,
  }) async {
    final Map<String, dynamic> data = await _callWithDb(
      'infomatrix_core_list_pending_notification_events_json',
      <String, dynamic>{'limit': limit},
    );
    final List<dynamic> rows = data._listValue;
    return rows
        .whereType<Map<String, dynamic>>()
        .map(NotificationEventModel.fromJson)
        .toList(growable: false);
  }

  @override
  Future<int> acknowledgeNotificationEvents(List<String> eventIDs) async {
    final Map<String, dynamic> data = await _callWithDb(
      'infomatrix_core_ack_notification_events_json',
      <String, dynamic>{'event_ids': eventIDs},
    );
    return (data['acknowledged'] as num?)?.toInt() ?? 0;
  }

  @override
  Future<ItemModel> patchItemState(
    ItemModel item, {
    bool? isRead,
    bool? isStarred,
    bool? isSavedForLater,
    bool? isArchived,
  }) async {
    final Map<String, dynamic> data = await _callWithDb(
      'infomatrix_core_patch_item_state_json',
      <String, dynamic>{
        'item_id': item.id,
        'is_read': isRead,
        'is_starred': isStarred,
        'is_saved_for_later': isSavedForLater,
        'is_archived': isArchived,
      },
    );

    return item.copyWith(
      isRead: data['is_read'] as bool? ?? item.isRead,
      isStarred: data['is_starred'] as bool? ?? item.isStarred,
      isSavedForLater:
          data['is_saved_for_later'] as bool? ?? item.isSavedForLater,
      isArchived: data['is_archived'] as bool? ?? item.isArchived,
    );
  }

  Future<Map<String, dynamic>> _callWithDb(
    String symbol,
    Map<String, dynamic> payload,
  ) async {
    _dbPath ??= await defaultDbPath();
    final request = <String, dynamic>{
      'db_path': _dbPath,
      ...payload,
    };
    const networkCalls = {
      'infomatrix_core_add_subscription_json',
      'infomatrix_core_subscribe_input_json',
      'infomatrix_core_discover_site_json',
      'infomatrix_core_refresh_feed_json',
      'infomatrix_core_refresh_due_json',
      'infomatrix_core_fetch_fulltext_json',
    };
    final needsNetwork = networkCalls.contains(symbol) ||
        (symbol == 'infomatrix_core_create_entry_json' &&
            payload['source_url'] != null);
    return (needsNetwork ? _networkBindings : _bindings)
        .callWithInput(symbol, request);
  }
}

extension on Map<String, dynamic> {
  List<dynamic> get _listValue {
    final dynamic rows = this['_list'];
    if (rows is List<dynamic>) {
      return rows;
    }
    return <dynamic>[];
  }
}
