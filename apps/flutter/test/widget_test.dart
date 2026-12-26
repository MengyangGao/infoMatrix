import 'package:infomatrix_shell/app.dart';
import 'package:infomatrix_shell/core/models.dart';
import 'package:infomatrix_shell/core/reader_presentation.dart';
import 'package:infomatrix_shell/core/reader_backend.dart';
import 'package:infomatrix_shell/core/library_backup_files.dart';
import 'package:infomatrix_shell/ui/reader_shell_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeBackend extends ReaderBackend {
  int backupRestores = 0;
  @override
  Future<String> exportLibraryBackup() async => 'portable-fixture';
  @override
  Future<LibraryBackupSummary> previewLibraryBackup(String archive) async {
    if (archive != 'portable-fixture') {
      throw ReaderBackendException('invalid backup');
    }
    return const LibraryBackupSummary(feeds: 1, entries: 2, groups: 0);
  }

  @override
  Future<LibraryBackupSummary> restoreLibraryBackup(String archive) async {
    backupRestores++;
    if (archive != 'portable-fixture') {
      throw ReaderBackendException('invalid backup');
    }
    return const LibraryBackupSummary(feeds: 1, entries: 2, groups: 0);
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
    return ItemModel(
      id: id ?? 'entry-1',
      title: title,
      kind: kind ?? 'note',
      sourceKind: sourceKind ?? 'manual',
      sourceID: sourceID,
      sourceURL: sourceURL,
      sourceTitle: sourceTitle,
      canonicalUrl: canonicalURL,
      publishedAt: null,
      summaryPreview: summary,
      summary: summary,
      contentHTML: contentHTML,
      contentText: contentText,
      isRead: false,
      isStarred: false,
      isSavedForLater: true,
      isArchived: false,
    );
  }

  @override
  Future<String> addSubscription(String feedUrl, {String? title}) async {
    return 'feed-2';
  }

  @override
  Future<SubscriptionResultModel> subscribeInput(String inputUrl) async {
    return const SubscriptionResultModel(
      feedId: 'feed-1',
      resolvedFeedUrl: 'https://example.com/feed.xml',
      subscriptionSource: 'direct_feed',
    );
  }

  @override
  Future<DiscoverResult> discoverSite(String siteUrl) async {
    return const DiscoverResult(
      normalizedSiteUrl: 'https://example.com',
      discoveredFeeds: <DiscoverFeedCandidate>[],
      warnings: <String>[],
    );
  }

  @override
  Future<OpmlImportResult> importOpml(String opmlXml) async {
    return const OpmlImportResult(
      parsedFeedCount: 1,
      uniqueFeedCount: 1,
      groupedFeedCount: 0,
    );
  }

  @override
  Future<OpmlExportResult> exportOpml() async {
    return const OpmlExportResult(
      opmlXml:
          '<?xml version="1.0" encoding="UTF-8"?><opml version="2.0"></opml>',
      feedCount: 1,
    );
  }

  @override
  Future<String> defaultDbPath() async => '/tmp/infomatrix-test.db';

  @override
  Future<FeedGroupModel> createGroup(String name) async {
    return FeedGroupModel(id: 'group-1', name: name);
  }

  @override
  Future<void> deleteFeed(String feedId) async {}

  @override
  Future<CoreHealth> health() async =>
      const CoreHealth(status: 'ok', version: 'test');

  @override
  Future<List<FeedModel>> listFeeds() async {
    return const <FeedModel>[
      FeedModel(
        id: 'feed-1',
        title: 'Example Feed',
        feedUrl: 'https://example.com/feed.xml',
        feedType: 'rss',
        groups: <FeedGroupModel>[
          FeedGroupModel(id: 'group-1', name: 'Tech'),
        ],
      ),
    ];
  }

  @override
  Future<List<FeedGroupModel>> listGroups() async {
    return const <FeedGroupModel>[
      FeedGroupModel(id: 'group-1', name: 'Tech'),
    ];
  }

  @override
  Future<List<ItemModel>> listItems(
    String feedId, {
    int limit = 100,
    String? searchQuery,
  }) async {
    return const <ItemModel>[
      ItemModel(
        id: 'item-1',
        title: 'Hello InfoMatrix',
        kind: 'article',
        sourceKind: 'feed',
        canonicalUrl: 'https://example.com/post',
        isRead: false,
        isStarred: false,
        isSavedForLater: false,
        isArchived: false,
      ),
    ];
  }

  @override
  Future<List<ItemModel>> listAllItems({
    int limit = 200,
    String? searchQuery,
    String filter = 'all',
    String? kind,
  }) async {
    return const <ItemModel>[
      ItemModel(
        id: 'note-1',
        title: 'Quick note',
        kind: 'note',
        sourceKind: 'manual',
        isRead: false,
        isStarred: false,
        isSavedForLater: false,
        isArchived: false,
      ),
    ];
  }

  @override
  Future<ItemScopeCounts> itemCounts() async {
    return const ItemScopeCounts(
      all: 1,
      unread: 1,
      starred: 0,
      later: 0,
      notes: 1,
      archive: 0,
    );
  }

  @override
  Future<ItemModel> itemDetail(String itemID) async {
    return const ItemModel(
      id: 'item-1',
      title: 'Hello InfoMatrix',
      kind: 'article',
      sourceKind: 'feed',
      canonicalUrl: 'https://example.com/post',
      publishedAt: '2026-01-01T00:00:00Z',
      summaryPreview: 'A detail view',
      summary: 'A detail view',
      contentText: 'Body',
      isRead: false,
      isStarred: false,
      isSavedForLater: false,
      isArchived: false,
    );
  }

  @override
  Future<ItemModel> fetchFullText(String itemID) async {
    return itemDetail(itemID);
  }

  @override
  Future<ItemModel> patchItemState(
    ItemModel item, {
    bool? isRead,
    bool? isStarred,
    bool? isSavedForLater,
    bool? isArchived,
  }) async {
    return item.copyWith(
      isRead: isRead,
      isStarred: isStarred,
      isSavedForLater: isSavedForLater,
      isArchived: isArchived,
    );
  }

  @override
  Future<void> updateFeed(
    String feedId, {
    String? title,
    bool? autoFullText,
  }) async {}

  @override
  Future<void> updateFeedGroup(
    String feedId, {
    String? groupId,
  }) async {}

  @override
  Future<RefreshResult> refreshFeed(String feedId) async {
    return const RefreshResult(
        status: 'updated', fetchedHttpStatus: 200, itemCount: 1);
  }

  @override
  Future<RefreshDueResult> refreshDueFeeds({int limit = 20}) async {
    return const RefreshDueResult(refreshedCount: 1, totalItemCount: 1);
  }

  @override
  Future<GlobalNotificationSettings> globalNotificationSettings() async {
    return GlobalNotificationSettings(
      backgroundRefreshEnabled: true,
      backgroundRefreshIntervalMinutes: 15,
      digestPolicy: const DigestPolicy(
        enabled: false,
        intervalMinutes: 60,
        maxItems: 20,
      ),
      defaultFeedSettings: const NotificationSettings(
        enabled: true,
        mode: NotificationMode.immediate,
        digestPolicy: DigestPolicy(
          enabled: false,
          intervalMinutes: 60,
          maxItems: 20,
        ),
        quietHours: QuietHours(
          enabled: false,
          startMinute: 22 * 60,
          endMinute: 7 * 60,
        ),
        minimumIntervalMinutes: 60,
        highPriority: false,
        keywordInclude: <String>[],
        keywordExclude: <String>[],
      ),
    );
  }

  @override
  Future<GlobalNotificationSettings> updateGlobalNotificationSettings(
    GlobalNotificationSettings settings,
  ) async {
    return settings;
  }

  @override
  Future<NotificationSettings> feedNotificationSettings(String feedId) async {
    return const NotificationSettings(
      enabled: true,
      mode: NotificationMode.immediate,
      digestPolicy: DigestPolicy(
        enabled: false,
        intervalMinutes: 60,
        maxItems: 20,
      ),
      quietHours: QuietHours(
        enabled: false,
        startMinute: 22 * 60,
        endMinute: 7 * 60,
      ),
      minimumIntervalMinutes: 60,
      highPriority: false,
      keywordInclude: <String>[],
      keywordExclude: <String>[],
    );
  }

  @override
  Future<NotificationSettings> updateFeedNotificationSettings(
    String feedId,
    NotificationSettings settings,
  ) async {
    return settings;
  }

  @override
  Future<RefreshSettings> feedRefreshSettings(String feedId) async {
    return const RefreshSettings(enabled: true, intervalMinutes: 15);
  }

  @override
  Future<RefreshSettings> updateFeedRefreshSettings(
    String feedId,
    RefreshSettings settings,
  ) async {
    return settings;
  }

  @override
  Future<RefreshSettings> deleteFeedRefreshSettings(String feedId) async {
    return const RefreshSettings(enabled: true, intervalMinutes: 15);
  }

  @override
  Future<RefreshSettings> groupRefreshSettings(String groupId) async {
    return const RefreshSettings(enabled: true, intervalMinutes: 15);
  }

  @override
  Future<RefreshSettings> updateGroupRefreshSettings(
    String groupId,
    RefreshSettings settings,
  ) async {
    return settings;
  }

  @override
  Future<RefreshSettings> deleteGroupRefreshSettings(String groupId) async {
    return const RefreshSettings(enabled: true, intervalMinutes: 15);
  }

  @override
  Future<List<NotificationEventModel>> listPendingNotificationEvents({
    int limit = 50,
  }) async {
    return const <NotificationEventModel>[
      NotificationEventModel(
        id: 'event-1',
        feedId: 'feed-1',
        entryId: 'item-1',
        title: 'New article',
        body: 'A new article is available',
        mode: NotificationMode.immediate,
        deliveryState: NotificationDeliveryState.pending,
        reason: 'new_item',
        createdAt: '2026-01-01T00:00:00Z',
        readyAt: '2026-01-01T00:00:00Z',
        deliveredAt: null,
        suppressedAt: null,
      ),
    ];
  }

  @override
  Future<int> acknowledgeNotificationEvents(List<String> eventIDs) async {
    return eventIDs.length;
  }
}

class _RecordingBackend extends _FakeBackend {
  final List<Map<String, Object?>> patchCalls = <Map<String, Object?>>[];

  @override
  Future<ItemModel> patchItemState(
    ItemModel item, {
    bool? isRead,
    bool? isStarred,
    bool? isSavedForLater,
    bool? isArchived,
  }) async {
    patchCalls.add(<String, Object?>{
      'item_id': item.id,
      'is_read': isRead,
      'is_starred': isStarred,
      'is_saved_for_later': isSavedForLater,
      'is_archived': isArchived,
    });
    return super.patchItemState(
      item,
      isRead: isRead,
      isStarred: isStarred,
      isSavedForLater: isSavedForLater,
      isArchived: isArchived,
    );
  }
}

class _PagedBackend extends _FakeBackend {
  final List<int> listItemLimits = <int>[];

  @override
  Future<List<ItemModel>> listItems(
    String feedId, {
    int limit = 100,
    String? searchQuery,
  }) async {
    listItemLimits.add(limit);
    final itemCount = limit > 260 ? 260 : limit;
    return List<ItemModel>.generate(
      itemCount,
      (index) => ItemModel(
        id: 'item-$index',
        title: 'Hello InfoMatrix $index',
        kind: 'article',
        sourceKind: 'feed',
        canonicalUrl: 'https://example.com/post/$index',
        isRead: false,
        isStarred: false,
        isSavedForLater: false,
        isArchived: false,
      ),
      growable: false,
    );
  }
}

class _NoFeedBackend extends _FakeBackend {
  @override
  Future<List<FeedModel>> listFeeds() async => const <FeedModel>[];

  @override
  Future<List<FeedGroupModel>> listGroups() async => const <FeedGroupModel>[];
}

class _DiscoveryFallbackBackend extends _FakeBackend {
  final List<String> subscribeInputs = <String>[];
  final List<String> refreshedFeedIds = <String>[];

  @override
  Future<SubscriptionResultModel> subscribeInput(String inputUrl) async {
    subscribeInputs.add(inputUrl);
    return const SubscriptionResultModel(
      feedId: 'feed-1',
      resolvedFeedUrl: 'https://example.com/feed.xml',
      subscriptionSource: 'fallback_direct_feed',
    );
  }

  @override
  Future<DiscoverResult> discoverSite(String siteUrl) async {
    return DiscoverResult(
      normalizedSiteUrl: siteUrl,
      discoveredFeeds: const <DiscoverFeedCandidate>[],
      warnings: const <String>['no autodiscovery links found'],
    );
  }

  @override
  Future<RefreshResult> refreshFeed(String feedId) async {
    refreshedFeedIds.add(feedId);
    return super.refreshFeed(feedId);
  }
}

class _BookmarkFullTextFailureBackend extends _NoFeedBackend {
  final List<ItemModel> entries = <ItemModel>[];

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
    final item = ItemModel(
      id: id ?? 'bookmark-1',
      title: title.trim().isEmpty ? 'Saved Article' : title,
      kind: kind ?? 'bookmark',
      sourceKind: sourceKind ?? 'web',
      sourceID: sourceID,
      sourceURL: sourceURL,
      sourceTitle: sourceTitle,
      canonicalUrl: canonicalURL,
      publishedAt: null,
      summaryPreview: summary,
      summary: summary,
      contentHTML: contentHTML,
      contentText: contentText,
      isRead: false,
      isStarred: false,
      isSavedForLater: false,
      isArchived: false,
    );
    entries.add(item);
    return item;
  }

  @override
  Future<ItemModel> patchItemState(
    ItemModel item, {
    bool? isRead,
    bool? isStarred,
    bool? isSavedForLater,
    bool? isArchived,
  }) async {
    final updated = item.copyWith(
      isRead: isRead,
      isStarred: isStarred,
      isSavedForLater: isSavedForLater,
      isArchived: isArchived,
    );
    final index = entries.indexWhere((value) => value.id == item.id);
    if (index >= 0) {
      entries[index] = updated;
    }
    return updated;
  }

  @override
  Future<List<ItemModel>> listAllItems({
    int limit = 200,
    String? searchQuery,
    String filter = 'all',
    String? kind,
  }) async {
    final filtered = entries.where((item) {
      if (kind != null && item.kind != kind) {
        return false;
      }
      if (filter == 'later') {
        return item.isSavedForLater && !item.isArchived;
      }
      return !item.isArchived;
    }).toList(growable: false);
    return filtered.take(limit).toList(growable: false);
  }

  @override
  Future<ItemScopeCounts> itemCounts() async {
    final later = entries.where((item) => item.isSavedForLater).length;
    return ItemScopeCounts(
      all: entries.length,
      unread: entries.where((item) => !item.isRead).length,
      starred: entries.where((item) => item.isStarred).length,
      later: later,
      notes: entries.where((item) => item.kind == 'note').length,
      archive: entries.where((item) => item.isArchived).length,
    );
  }

  @override
  Future<ItemModel> itemDetail(String itemID) async {
    return entries.firstWhere((item) => item.id == itemID);
  }

  @override
  Future<ItemModel> fetchFullText(String itemID) async {
    throw ReaderBackendException('offline');
  }
}

void main() {
  testWidgets(
      'backup dialog saves a file and restores only after a file is selected',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final backend = _FakeBackend();
    final files = _MemoryBackupFiles();
    await tester.pumpWidget(MaterialApp(
        home: ReaderShellPage(backend: backend, backupFiles: files)));
    await tester.pumpAndSettle();
    Future<void> choose(String action) async {
      await tester.tap(find.byTooltip('更多操作'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('资料库备份与恢复…'));
      await tester.pumpAndSettle();
      expect(find.textContaining('全新的空资料库'), findsOneWidget);
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
    }

    await choose('导出备份');
    expect(files.saved, 'portable-fixture');
    expect(find.textContaining('资料库备份已保存'), findsOneWidget);
    await choose('从备份恢复');
    expect(backend.backupRestores, 0); // canceled native picker
    files.selected = 'portable-fixture';
    await choose('从备份恢复');
    expect(find.textContaining('试恢复 2 条内容'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(backend.backupRestores, 0);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(backend.backupRestores, 0);
    await choose('从备份恢复');
    await tester.tap(find.text('确认恢复'));
    await tester.pumpAndSettle();
    expect(backend.backupRestores, 1);
    expect(find.textContaining('已恢复 2 条内容'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('renders shell with fake backend', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      InfoMatrixApp(backendFactory: () => _FakeBackend()),
    );

    await tester.pumpAndSettle();

    expect(find.text('InfoMatrix'), findsOneWidget);
    expect(find.text('收件箱'), findsWidgets);
    expect(find.text('分类'), findsOneWidget);
    expect(find.text('Tech'), findsWidgets);
    expect(find.textContaining('1 条内容'), findsWidgets);
    expect(find.textContaining('资料已就绪'), findsOneWidget);
    expect(find.text('智能订阅'), findsOneWidget);
    expect(find.text('刷新'), findsOneWidget);
  });

  testWidgets('selecting an unread item marks it read', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final backend = _RecordingBackend();

    await tester.pumpWidget(
      InfoMatrixApp(backendFactory: () => backend),
    );

    await tester.pumpAndSettle();
    await tester.tap(find.text('Example Feed').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hello InfoMatrix').first);
    await tester.pumpAndSettle();

    expect(backend.patchCalls, isNotEmpty);
    expect(
      backend.patchCalls.any((call) => call['is_read'] == true),
      isTrue,
    );
  });

  testWidgets('load more expands the feed list limit', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final backend = _PagedBackend();

    await tester.pumpWidget(
      InfoMatrixApp(backendFactory: () => backend),
    );

    await tester.pumpAndSettle();
    await tester.tap(find.text('Example Feed').first);
    await tester.pumpAndSettle();

    expect(find.text('加载更多'), findsOneWidget);
    await tester.tap(find.text('加载更多'));
    await tester.pumpAndSettle();

    expect(backend.listItemLimits, isNotEmpty);
    expect(backend.listItemLimits.first, 250);
    expect(backend.listItemLimits.last, 350);
  });

  testWidgets('special scopes load entries when there are no feeds',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      InfoMatrixApp(backendFactory: () => _NoFeedBackend()),
    );

    await tester.pumpAndSettle();

    expect(find.text('Quick note'), findsWidgets);
    expect(find.textContaining('1 条内容'), findsWidgets);
  });

  testWidgets('site discovery fallback refreshes the new subscription',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final backend = _DiscoveryFallbackBackend();

    await tester.pumpWidget(
      InfoMatrixApp(backendFactory: () => backend),
    );

    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Feed URL 或站点 URL'),
      'https://example.com',
    );
    await tester.pump();
    await tester.tap(find.widgetWithText(OutlinedButton, '站点发现'));
    await tester.pumpAndSettle();

    expect(backend.subscribeInputs, <String>['https://example.com']);
    expect(backend.refreshedFeedIds, <String>['feed-1']);
    expect(find.textContaining('已改用智能订阅'), findsOneWidget);
  });

  testWidgets('bookmark remains saved when full text fetch fails',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final backend = _BookmarkFullTextFailureBackend();
    await tester.pumpWidget(
      InfoMatrixApp(backendFactory: () => backend),
    );

    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '网页').first);
    await tester.pumpAndSettle();

    final dialogFields = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(dialogFields.at(0), 'https://example.com/saved');
    await tester.pump();
    await tester.tap(find.descendant(
      of: find.byType(Dialog),
      matching: find.widgetWithText(FilledButton, '保存'),
    ));
    await tester.pumpAndSettle();

    expect(backend.entries.single.isSavedForLater, isTrue);
    expect(find.text('Saved Article'), findsWidgets);
    expect(find.textContaining('全文抓取失败'), findsOneWidget);
  });

  test('reader presentation contract can represent sidebar and detail state',
      () {
    const state = ReaderScreenState(
      headerTitle: '收件箱',
      headerSubtitle: '42 条内容',
      sidebarSections: <ReaderSidebarSectionState>[
        ReaderSidebarSectionState(
          id: 'special',
          title: '首页',
          rows: <ReaderSidebarRowState>[
            ReaderSidebarRowState(
              id: '__all_items__',
              title: '全部',
              iconName: 'tray.full',
              badgeCount: 42,
              isSelected: true,
            ),
          ],
        ),
      ],
      detailPane: ReaderDetailPaneState(
        title: 'Hello InfoMatrix',
        subtitle: 'example.com',
        bodyPreview: 'Preview text',
        metadata: <String>['article', 'feed'],
      ),
      isLoading: false,
      errorMessage: null,
      syncStatusLine: 'iCloud 可用 · 待同步 0 条',
    );

    expect(state.headerTitle, '收件箱');
    expect(state.sidebarSections.single.rows.single.title, '全部');
    expect(state.detailPane?.metadata, contains('feed'));
    expect(state.syncStatusLine, contains('待同步'));
  });
}

class _MemoryBackupFiles implements LibraryBackupFiles {
  String? selected;
  String? saved;
  @override
  Future<String?> pick() async => selected;
  @override
  Future<bool> save(String archive) async {
    saved = archive;
    return true;
  }
}
