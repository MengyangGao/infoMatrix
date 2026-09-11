//! Idempotent replay. Each event commits with its receipt; failed events remain retryable.
use super::*;

impl Storage {
    /// Replay events in time order. Prior successful events remain committed if a later
    /// event fails; retrying the batch skips those receipts and resumes safely.
    pub fn apply_sync_events(&mut self, events: &[SyncEventRecord]) -> Result<usize, StorageError> {
        let mut ordered = events
            .iter()
            .map(|event| Ok((Self::sync_time(&event.created_at)?, event)))
            .collect::<Result<Vec<_>, StorageError>>()?;
        ordered.sort_by(|(ta, a), (tb, b)| ta.cmp(tb).then_with(|| a.id.cmp(&b.id)));
        let mut applied = 0;
        for (_, event) in ordered {
            if !["created", "updated", "deleted"].contains(&event.event_type.as_str()) {
                return Err(StorageError::Serialization(format!(
                    "unsupported sync event: {}",
                    event.event_type
                )));
            }
            self.conn.execute_batch("SAVEPOINT sync_replay_event")?;
            let result = self.replay_one(event);
            match result {
                Ok(count) => {
                    self.conn.execute_batch("RELEASE sync_replay_event")?;
                    applied += count;
                }
                Err(error) => {
                    self.conn.execute_batch(
                        "ROLLBACK TO sync_replay_event; RELEASE sync_replay_event",
                    )?;
                    return Err(error);
                }
            }
        }
        Ok(applied)
    }

    fn replay_one(&mut self, event: &SyncEventRecord) -> Result<usize, StorageError> {
        let inserted = self.conn.execute(
            "INSERT OR IGNORE INTO sync_receipts(event_id, received_at) VALUES (?1, ?2)",
            params![event.id, Utc::now().to_rfc3339()],
        )?;
        if inserted == 0 {
            return Ok(0);
        }
        let (domain, key) = self.sync_clock_key(event)?;
        let previous = self.conn.query_row(
            "SELECT created_at, event_id FROM sync_entity_versions WHERE entity_type=?1 AND entity_key=?2",
            params![domain, key], |row| Ok((row.get::<_, String>(0)?, row.get::<_, String>(1)?))).optional()?;
        if let Some((time, id)) = previous {
            if (Self::sync_time(&time)?, id.as_str())
                >= (Self::sync_time(&event.created_at)?, event.id.as_str())
            {
                return Ok(0);
            }
        }
        let count = self.apply_sync_events_untracked(std::slice::from_ref(event))?;
        self.record_sync_clock(event)?;
        Ok(count)
    }

    fn sync_time(value: &str) -> Result<DateTime<Utc>, StorageError> {
        DateTime::parse_from_rfc3339(value).map(|value| value.with_timezone(&Utc)).map_err(
            |error| StorageError::Serialization(format!("invalid sync timestamp: {error}")),
        )
    }

    fn sync_clock_key(&self, event: &SyncEventRecord) -> Result<(String, String), StorageError> {
        let payload: serde_json::Value = serde_json::from_str(&event.payload_json)
            .map_err(|error| StorageError::Serialization(error.to_string()))?;
        let domain =
            if event.entity_type == "entry_content" { "entry" } else { event.entity_type.as_str() };
        let field = match domain {
            "feed" | "feed_membership" | "notification_settings" | "feed_refresh_settings" => {
                "feed_url"
            }
            "feed_group" => "name",
            "group_refresh_settings" => "group_name",
            "entry" | "notification_globals" => "",
            "item_state" => {
                let id = self.resolve_entry_id_by_identity(
                    payload["item_id"].as_str(),
                    payload["canonical_url"].as_str(),
                    payload["external_item_id"].as_str(),
                    payload["feed_url"].as_str(),
                )?;
                return Ok((domain.to_owned(), id.unwrap_or_else(|| event.entity_id.clone())));
            }
            other => {
                return Err(StorageError::Serialization(format!(
                    "unsupported sync entity: {other}"
                )));
            }
        };
        let key = payload.get(field).and_then(|value| value.as_str()).unwrap_or(&event.entity_id);
        let key = if ["feed_group", "group_refresh_settings"].contains(&domain) {
            key.to_lowercase()
        } else {
            key.to_owned()
        };
        Ok((domain.to_owned(), key))
    }

    pub(super) fn record_sync_clock(&self, event: &SyncEventRecord) -> Result<(), StorageError> {
        let (domain, key) = self.sync_clock_key(event)?;
        self.conn.execute(
            "INSERT INTO sync_entity_versions(entity_type, entity_key, created_at, event_id) VALUES (?1, ?2, ?3, ?4)
             ON CONFLICT(entity_type, entity_key) DO UPDATE SET created_at=excluded.created_at, event_id=excluded.event_id",
            params![domain, key, event.created_at, event.id])?;
        Ok(())
    }
}
