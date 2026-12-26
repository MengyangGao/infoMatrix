# Storage and identity

SQLite is the source of truth. Schema version **5** is tracked by `PRAGMA user_version`; migration runs transactionally when the version changes. Existing unified rows are not backfilled again on every request. Connections enable WAL and a busy timeout.

## Tables

| Domain | Main tables |
| --- | --- |
| Subscriptions | `feeds`, `feed_groups`, `group_memberships` |
| Library | `entries`, `entry_contents`, `entry_states`, `entry_sources`, `entry_search` |
| Fetch and discovery | `fetch_logs`, `discovery_cache`, `icons`, refresh scheduling tables |
| Notifications | settings, signatures, events, digests and audit state |
| Sync | `sync_events`, `sync_receipts`, `sync_entity_versions` |
| Configuration | `app_settings` |

Legacy `items` tables remain for migration compatibility. Obsolete push endpoint schema also remains harmlessly in old migrations; there is no active remote push implementation. Removing historical tables needs a separate, tested data migration.

## Identity and content

New parsed article IDs are SHA256-derived from the feed identity and external GUID, falling back to URL/content identity. Manual entries use UUIDs. Empty GUIDs do not count as identities. Refresh resolves existing same-source GUID/URL rows before inserting, preserving pre-upgrade IDs and read state. Cross-source ID collisions fail instead of overwriting another feed.

`entry_contents.content_origin` distinguishes feed text from explicitly captured page text. A feed update cannot silently replace a saved full-text body. Feed/body updates and FTS maintenance share the storage path. FTS5 covers normal token queries; CJK queries also use a literal substring fallback. That fallback can scan matching content and is not a benchmarked large-library search engine.

Local user mutations and their sync journal writes are atomic. Replay receipt/version writes share a transaction with the applied change; see [sync](sync.md).

## Data directories and backups

An explicit `INFOMATRIX_DB_PATH` selects a separate database. Otherwise Rust uses the platform application-data location and preserves an existing legacy location. Apple mobile uses Foundation Application Support; Flutter Android resolves Application Support before opening native storage. Tests use temporary directories.

SQLite WAL is live data. For a complete physical database copy, use SQLite's backup API for a consistent running-app backup, or close the app before copying the database and its sidecars together. Migration is forward-only; keep a backup before opening a valuable library with a new development build. OPML exports subscriptions, not notes, read states or captured content.


## Portable library backups

The Apple and Flutter shells expose the Rust backup API through native file dialogs. Format
`infomatrix-library`, version 1, contains schema version 5, creation time, a SHA-256 checksum
and ordered tables with exact column names and typed rows. The checksum detects accidental
corruption; it is not a signature or proof of origin. JSON is unencrypted.

Included: `feeds`, `feed_groups`, `group_memberships`, `entries`, `entry_contents`,
`entry_states`, `entry_sources`, `notification_settings`, `feed_refresh_settings`,
`group_refresh_settings`, `app_settings`, `sync_events`, `sync_receipts`, and
`sync_entity_versions`. Device-specific icons, discovery/fetch caches, network audit logs,
notification delivery queues and legacy duplicate item tables are excluded. The FTS index
is rebuilt from restored content. Platform preferences and account credentials are not part
of the archive. Restoring does not enable CloudKit or perform network requests.

Export uses one SQLite read transaction, so WAL changes cannot split the snapshot. Restore
checks format/version, inventory, checksum, column/type/boolean/embedded-JSON validity and
foreign keys. A `BEGIN IMMEDIATE` transaction checks emptiness and inserts all data before
committing, preventing a concurrent writer from racing the emptiness check. A validation or
insert failure rolls back all inserts. Existing included rows or legacy items cause rejection;
no rows are deleted to make room. The portable archive is not a merge/import protocol.

Both shells bound file reads to 64 MiB. Rust enforces the same byte cap and 200,000 total
rows; large libraries need SQLite's physical backup tools. New schema/format versions are
rejected until explicit compatibility is implemented. Sync journal/receipt history is retained
without emitting new mutations during restore.

### Upgrade and confirmation in 0.3.0

For 0.1.5 databases that predate the content-origin field, migration uses the difference between
source and body timestamps as a signal for earlier manual captures. This cannot recover content
already replaced in an old library. A historical ALTER TABLE may place a setting at the end of
a table. Restore requires the full set of column names exactly once and maps them to local order.

Both clients trial-restore the selected bytes into a separate in-memory SQLite database. They
show the resulting counts before asking for confirmation. Cancellation discards the preview.
Confirmation passes the same bytes to the normal restore operation, which validates again and
rechecks the destination under its write lock. Preview does not guarantee the destination is empty.
