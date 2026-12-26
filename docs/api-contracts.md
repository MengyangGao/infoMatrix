# API Contracts (Internal)

The current C ABI metadata reports API version 4. Native JSON buffers must be freed with `infomatrix_core_free_string`; both shells do so in the same worker/task that performs the call. `ffi_bridge` catches unwind panics and returns the ordinary error envelope.

## Shared Core Façade

The `app_core` crate is the canonical orchestration layer for the most common UI-shell actions:

- subscription by feed URL
- site discovery and subscription
- feed, group, item, and detail listing
- search queries across feed and inbox scopes
- item state mutations
- manual unified entry creation
- refresh coordination for feed parsing and persistence

Both `app_server` and `ffi_bridge` should map their CRUD-style endpoints to this layer so the Apple and Flutter shells stay behaviorally aligned.

## Search Contract

Input:

- `feed_id: Option<&str>`
- `limit: usize`
- `search_query: Option<&str>`
- `filter: ItemListFilter`
- optional `kind: EntryKind`

Output:

- deterministic item summaries sorted by publish time and row update time
- feed-scoped searches are constrained to the selected feed
- inbox-scoped searches respect the active filter and optional kind

## Discovery Contract

Input:

- `site_url: &str`

Output:

- `DiscoveryResult`
  - normalized site URL
  - validated feed candidates
  - site metadata
  - diagnostics/warnings

## Parser Contract

Input:

- raw bytes
- optional content-type
- source feed id

Output:

- normalized feed metadata
- normalized item list
- parse diagnostics

## Storage Contract

Operations:

- initialize/migrate schema
- upsert feed
- insert/update normalized items
- mutate item states (read/star/later/archive)
- query feeds/items with indexed sort orders
- query aggregated item scope counts
- query due feeds for background refresh
- update refresh metadata and fetch logs
- persist icon asset metadata
- list pending sync events
- acknowledge processed sync events

## Sync Queue Contract (Current Local API)

Endpoints:

- `GET /api/v1/sync/events?limit=N`
  - returns pending events (`processed_at IS NULL`) sorted by `created_at ASC`
- `POST /api/v1/sync/events/ack`
  - input: `{ "event_ids": ["event-id"] }`
  - output: `{ "acknowledged": <count> }`

Replay is exposed at `POST /api/v1/sync/events/apply`. Events apply transactionally with receipts and deterministic domain versions; see [sync semantics](sync.md).

## Background Refresh Contract (Current Local API)

Endpoints:

- `GET /api/v1/feeds/due?limit=N`
  - output: list of feeds with `id`, `title`, `feed_url`, `next_scheduled_fetch_at`, `failure_count`, `health_state`
- `POST /api/v1/refresh/due?limit=N`
  - output: `{ "refreshed_count": <count>, "failed_count": <count>, "total_item_count": <count>, "results": [...] }`
- `POST /api/v1/refresh/{feed_id}`
  - output: per-feed refresh result with `feed_id`, `status`, `fetched_http_status`, and `item_count`

Refresh results also include notification accounting:

- `notification_count`
- `suppressed_notification_count`

The server writes a refresh-attempt record and applies feed-level notification policy during the same refresh pipeline used for manual and background refreshes.

## Auto-Refresh Settings Contract (Current Local API)

Endpoints:

- `GET /api/v1/feeds/{feed_id}/refresh-settings`
  - output: effective refresh settings with inheritance applied
- `PUT /api/v1/feeds/{feed_id}/refresh-settings`
  - input: explicit per-feed refresh settings payload
  - output: stored per-feed refresh settings
- `DELETE /api/v1/feeds/{feed_id}/refresh-settings`
  - output: effective settings after the explicit override is removed
- `GET /api/v1/groups/{group_id}/refresh-settings`
  - output: effective group refresh settings with global fallback applied
- `PUT /api/v1/groups/{group_id}/refresh-settings`
  - input: explicit per-group refresh settings payload
  - output: stored per-group refresh settings
- `DELETE /api/v1/groups/{group_id}/refresh-settings`
  - output: effective settings after the explicit override is removed

Settings shape:

- `enabled: bool`
- `interval_minutes: u32`

Inheritance:

- feed override > group override > global background-refresh defaults
- disabled settings remove the feed from the due-feed schedule

## Notification Contract (Current Local API)

Endpoints:

- `GET /api/v1/notifications/settings`
  - output: global notification defaults (`background_refresh_enabled`, `background_refresh_interval_minutes`, digest defaults, and default feed settings)
- `PUT /api/v1/notifications/settings`
  - input: global notification defaults payload
  - output: stored global notification defaults
- `GET /api/v1/feeds/{feed_id}/notifications`
  - output: effective feed notification settings with global defaults applied as fallback
- `PUT /api/v1/feeds/{feed_id}/notifications`
  - input: per-feed notification settings payload
  - output: stored per-feed notification settings
- `GET /api/v1/notifications/pending?limit=N`
  - output: queued notification events ready for shell delivery
- `POST /api/v1/notifications/pending/ack`
  - input: `{ "event_ids": ["event-id"] }`
  - output: `{ "acknowledged": <count> }`

Delivery semantics:

- events are persisted before delivery
- the shell may poll and acknowledge pending events
- quiet hours, minimum intervals, digest batching, and keyword filters are applied before an event becomes deliverable
- a separate audit trail records whether an event was sent, queued, or suppressed

## Inbox Counts Contract (Current Local API)

Endpoints:

- `GET /api/v1/entries/counts`
  - output: `{ "all": <count>, "unread": <count>, "starred": <count>, "later": <count>, "archive": <count> }`

## Unified Entry Contract (Current Local API)

Endpoints:

- `GET /api/v1/entries`
  - list unified inbox entries
  - query parameters:
    - `filter=all|unread|starred|later|archive`
    - `kind=article|bookmark|note|quote`
    - `q=<search text>`
    - `limit=<count>`
- `POST /api/v1/entries`
  - input: unified entry payload (`title`, optional `kind`, `source_*`, content fields)
  - output: created entry detail
- `GET /api/v1/entries/{entry_id}`
  - output: unified entry detail
- `PATCH /api/v1/entries/{entry_id}`
  - update a note with `title` and `content_text`; non-note edits are rejected
- `DELETE /api/v1/entries/{entry_id}`
  - delete an entry and append its sync event
- `PATCH /api/v1/entries/{entry_id}/state`
  - input: item state patch (`is_read`, `is_starred`, `is_saved_for_later`, `is_archived`)
- `POST /api/v1/entries/{entry_id}/fulltext`
  - refresh extracted content for a unified entry

Legacy compatibility:

- `GET /api/v1/items`
- `GET /api/v1/items/{item_id}`
- `PATCH /api/v1/items/{item_id}/state`
- `POST /api/v1/items/{item_id}/fulltext`

## OPML Contract (Current Local API)

Endpoints:

- `GET /api/v1/opml/export`
  - output: `{ "opml_xml": "<xml...>", "feed_count": <count> }`
- `POST /api/v1/opml/import`
  - input: `{ "opml_xml": "<xml...>" }`
  - output:
    - `parsed_feed_count`
    - `unique_feed_count`
    - `grouped_feed_count`

FFI equivalents:

- `infomatrix_core_export_opml_json`
- `infomatrix_core_import_opml_json`

## Local Server Binding and Token Contract

The local HTTP server binds to `127.0.0.1:3199` by default. Non-loopback binds are rejected unless both conditions are true:

- `INFOMATRIX_ALLOW_REMOTE_BIND=1`
- `INFOMATRIX_API_TOKEN` is set to a non-empty token

When an API token is configured, protected `/api/v1/*` routes require:

- `Authorization: Bearer <INFOMATRIX_API_TOKEN>`

Public health and metadata routes remain available without a token:

- `GET /api/v1/health`
- `GET /api/v1/meta`


## Portable backup C ABI (version 4)

- `infomatrix_core_export_backup_json({db_path?})` returns `{archive_json}`.
- `infomatrix_core_preview_backup_json({archive_json})` returns `{feeds, entries, groups}`
  from an isolated in-memory restore. It ignores any supplied database path.
- `infomatrix_core_restore_backup_json({db_path?, archive_json})` returns `{feeds, entries, groups}`
  after a complete atomic restoration, or the ordinary error envelope.

The archive is a versioned JSON string, not a raw database path supplied to SQL. Export/read
transactions and restore validation live in `storage::backup`; shells only handle file dialogs
and display outcomes. The optional HTTP debugging server retains API version 3 and does not
expose portable backup operations. The Apple backup action is shown only for native services.
