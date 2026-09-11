-- Replay receipts and deterministic entity clocks are local sync metadata.
CREATE TABLE IF NOT EXISTS sync_receipts (
    event_id TEXT PRIMARY KEY,
    received_at TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS sync_entity_versions (
    entity_type TEXT NOT NULL,
    entity_key TEXT NOT NULL,
    created_at TEXT NOT NULL,
    event_id TEXT NOT NULL,
    PRIMARY KEY (entity_type, entity_key)
);
CREATE INDEX IF NOT EXISTS idx_entry_source_identity ON entry_sources(source_kind, source_id, entry_id);

ALTER TABLE entry_contents ADD COLUMN content_origin TEXT NOT NULL DEFAULT 'feed';
