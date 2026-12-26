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

-- v0.1.5 upsert_entries wrote identical timestamps to the source and its
-- content. A later full-text capture updated the content, leaving the source
-- timestamp unchanged. Preserve such captures through the first feed refresh.
UPDATE entry_contents SET content_origin = 'manual'
WHERE entry_id IN (SELECT entry_id FROM entry_sources WHERE source_kind <> 'feed');

UPDATE entry_contents SET content_origin = 'extracted'
WHERE entry_id IN (
    SELECT s.entry_id FROM entry_sources s
    JOIN entry_contents c ON c.entry_id = s.entry_id
    WHERE s.source_kind = 'feed' AND c.updated_at <> s.updated_at
);
