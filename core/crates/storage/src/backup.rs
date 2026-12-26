//! Versioned portable library snapshots. Restoration never overwrites an existing library.

use super::{Storage, StorageError};
use chrono::Utc;
use rusqlite::{Connection, TransactionBehavior, params_from_iter, types::Value as SqlValue};
use serde::{Deserialize, Serialize};
use serde_json::Value;
use sha2::{Digest, Sha256};

/// Maximum portable JSON archive size accepted by the core and native shells.
pub const MAX_BACKUP_BYTES: usize = 64 * 1024 * 1024;
const MAX_ROWS: usize = 200_000;
// Ordering respects foreign keys. SQL identifiers always come from this allowlist
// and the local migrated schema, never from an archive supplied by a caller.
const TABLES: &[&str] = &[
    "feeds",
    "feed_groups",
    "group_memberships",
    "entries",
    "entry_contents",
    "entry_states",
    "entry_sources",
    "notification_settings",
    "feed_refresh_settings",
    "group_refresh_settings",
    "app_settings",
    "sync_events",
    "sync_receipts",
    "sync_entity_versions",
];

#[derive(Debug, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
struct Table {
    name: String,
    columns: Vec<String>,
    rows: Vec<Vec<Value>>,
}

#[derive(Debug, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
struct Archive {
    format: String,
    version: u32,
    schema_version: u32,
    created_at: String,
    tables_sha256: String,
    tables: Vec<Table>,
}

/// Counts reported after a complete, atomic restoration.
#[derive(Debug, Serialize, Deserialize)]
pub struct BackupSummary {
    /// Number of restored subscriptions.
    pub feeds: usize,
    /// Number of restored articles, notes and saved links.
    pub entries: usize,
    /// Number of restored feed groups.
    pub groups: usize,
}

fn invalid(message: &str) -> StorageError {
    StorageError::InvalidInput(message.into())
}

fn encode<T: Serialize>(value: &T) -> Result<String, StorageError> {
    serde_json::to_string(value).map_err(|e| StorageError::Serialization(e.to_string()))
}

fn columns(db: &Connection, table: &str) -> Result<Vec<(String, String, bool)>, StorageError> {
    Ok(db
        .prepare(&format!("PRAGMA table_info({table})"))?
        .query_map([], |r| {
            Ok((r.get(1)?, r.get(2)?, r.get::<_, i64>(3)? != 0 || r.get::<_, i64>(5)? != 0))
        })?
        .collect::<Result<_, _>>()?)
}

impl Storage {
    /// Export one consistent read snapshot, including content, states, settings and sync history.
    /// Device caches, network logs, pending notifications and legacy duplicate tables are excluded.
    pub fn export_library_backup(&self) -> Result<String, StorageError> {
        let tx = self.conn.unchecked_transaction()?;
        let schema_version: u32 = tx.query_row("PRAGMA user_version", [], |r| r.get(0))?;
        if schema_version != 5 {
            return Err(invalid("Unsupported backup schema version."));
        }
        let (mut tables, mut bytes, mut total) = (Vec::new(), 0, 0);
        for &name in TABLES {
            let cols = columns(&tx, name)?;
            let mut statement = tx.prepare(&format!("SELECT * FROM {name} ORDER BY rowid"))?;
            let mut cursor = statement.query([])?;
            let mut rows = Vec::new();
            while let Some(row) = cursor.next()? {
                let values = (0..cols.len())
                    .map(|i| match row.get::<_, SqlValue>(i)? {
                        SqlValue::Null => Ok(Value::Null),
                        SqlValue::Integer(n) => Ok(Value::from(n)),
                        SqlValue::Real(n) => Ok(Value::from(n)),
                        SqlValue::Text(text) => Ok(Value::String(text)),
                        SqlValue::Blob(_) => {
                            Err(invalid("Binary data cannot be included in a portable backup."))
                        }
                    })
                    .collect::<Result<Vec<_>, StorageError>>()?;
                bytes += encode(&values)?.len() + 1;
                total += 1;
                if bytes > MAX_BACKUP_BYTES || total > MAX_ROWS {
                    return Err(invalid(
                        "Portable backup exceeds 64 MiB or 200,000 rows. Use SQLite's backup tools for larger libraries.",
                    ));
                }
                rows.push(values);
            }
            tables.push(Table {
                name: name.into(),
                columns: cols.into_iter().map(|c| c.0).collect(),
                rows,
            });
        }
        let checksum = format!("{:x}", Sha256::digest(encode(&tables)?.as_bytes()));
        let archive = Archive {
            format: "infomatrix-library".into(),
            version: 1,
            schema_version,
            created_at: Utc::now().to_rfc3339(),
            tables_sha256: checksum,
            tables,
        };
        let json = encode(&archive)?;
        if json.len() > MAX_BACKUP_BYTES {
            return Err(invalid("Portable backup exceeds 64 MiB."));
        }
        tx.commit()?;
        Ok(json)
    }

    /// Validate and restore a complete archive inside one exclusive-writer transaction.
    /// Any invalid row or concurrent writer causes rollback; no existing library rows are removed.
    pub fn restore_library_backup(&mut self, json: &str) -> Result<BackupSummary, StorageError> {
        if json.len() > MAX_BACKUP_BYTES {
            return Err(invalid("Backup exceeds the 64 MiB limit."));
        }
        let archive: Archive =
            serde_json::from_str(json).map_err(|_| invalid("Invalid library backup JSON."))?;
        if archive.format != "infomatrix-library"
            || archive.version != 1
            || archive.schema_version != 5
        {
            return Err(invalid("Unsupported library backup format or version."));
        }
        if archive.tables.len() != TABLES.len()
            || archive.tables.iter().zip(TABLES).any(|(table, name)| table.name != *name)
        {
            return Err(invalid("Backup table inventory does not match the supported format."));
        }
        if archive.tables.iter().map(|t| t.rows.len()).sum::<usize>() > MAX_ROWS {
            return Err(invalid("Backup exceeds the 200,000 row limit."));
        }
        if format!("{:x}", Sha256::digest(encode(&archive.tables)?.as_bytes()))
            != archive.tables_sha256
        {
            return Err(invalid(
                "Backup checksum mismatch. The file may be incomplete or changed.",
            ));
        }
        let tx = self.conn.transaction_with_behavior(TransactionBehavior::Immediate)?;
        let current_version: u32 = tx.query_row("PRAGMA user_version", [], |r| r.get(0))?;
        if current_version != archive.schema_version {
            return Err(invalid("Database and backup schema versions differ."));
        }
        for &name in TABLES.iter().chain(["items"].iter()) {
            let occupied: bool =
                tx.query_row(&format!("SELECT EXISTS(SELECT 1 FROM {name} LIMIT 1)"), [], |r| {
                    r.get(0)
                })?;
            if occupied {
                return Err(invalid(
                    "Restore requires an empty library, including settings and sync history. Existing data was not changed.",
                ));
            }
        }
        let mut summary = BackupSummary { feeds: 0, entries: 0, groups: 0 };
        for (table, &name) in archive.tables.iter().zip(TABLES) {
            let cols = columns(&tx, name)?;
            // Historical ALTER TABLE upgrades can place a column at a different
            // position than a clean install. Require a complete permutation and
            // bind in local order; archive identifiers never enter the SQL.
            let mismatch = || invalid("Backup columns do not match the supported schema.");
            if table.columns.len() != cols.len() {
                return Err(mismatch());
            }
            let positions = cols
                .iter()
                .map(|(name, _, _)| table.columns.iter().position(|c| c == name))
                .collect::<Option<Vec<_>>>()
                .ok_or_else(mismatch)?;
            let markers = vec!["?"; cols.len()].join(",");
            let mut insert = tx.prepare(&format!("INSERT INTO {name} VALUES({markers})"))?;
            for row in &table.rows {
                if row.len() != cols.len() {
                    return Err(invalid("Backup row width is invalid."));
                }
                let values = positions
                    .iter()
                    .map(|&position| &row[position])
                    .zip(&cols)
                    .map(|(value, (column, kind, required))| {
                        let sql = match value {
                            Value::Null if !required => SqlValue::Null,
                            Value::String(s) if kind == "TEXT" => SqlValue::Text(s.clone()),
                            Value::Number(n) if kind == "INTEGER" && n.is_i64() => {
                                SqlValue::Integer(n.as_i64().unwrap())
                            }
                            _ => {
                                return Err(invalid(
                                    "Backup contains an invalid or missing typed value.",
                                ));
                            }
                        };
                        if (column.starts_with("is_")
                            || [
                                "enabled",
                                "auto_full_text",
                                "quiet_hours_enabled",
                                "high_priority",
                            ]
                            .contains(&column.as_str()))
                            && !matches!(value.as_i64(), Some(0 | 1))
                        {
                            return Err(invalid("Backup contains an invalid boolean value."));
                        }
                        if column.ends_with("_json")
                            && let Some(text) = value.as_str()
                        {
                            serde_json::from_str::<Value>(text)
                                .map_err(|_| invalid("Backup contains invalid embedded JSON."))?;
                        }
                        Ok(sql)
                    })
                    .collect::<Result<Vec<_>, StorageError>>()?;
                insert.execute(params_from_iter(values))?;
            }
            match name {
                "feeds" => summary.feeds = table.rows.len(),
                "entries" => summary.entries = table.rows.len(),
                "feed_groups" => summary.groups = table.rows.len(),
                _ => {}
            }
        }
        tx.execute("DELETE FROM entry_search", [])?;
        tx.execute("INSERT INTO entry_search(entry_id,title,summary,content_text) SELECT e.id,e.title,e.summary,c.content_text FROM entries e LEFT JOIN entry_contents c ON c.entry_id=e.id", [])?;
        tx.commit()?;
        Ok(summary)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn database() -> Storage {
        let db = Storage::open(":memory:").unwrap();
        db.migrate().unwrap();
        db
    }

    fn fixture() -> Storage {
        let db = database();
        db.conn.execute("INSERT INTO entries(id,kind,title,raw_hash,created_at,row_updated_at) VALUES('note-1','note','施工笔记','hash','2026-09-12','2026-09-12')", []).unwrap();
        db.conn.execute("INSERT INTO entry_contents(entry_id,content_text,created_at,updated_at,content_origin) VALUES('note-1','保留缩进\n  archive details','2026-09-12','2026-09-12','manual')", []).unwrap();
        db.conn.execute("INSERT INTO entry_states(entry_id,is_starred,created_at,updated_at) VALUES('note-1',1,'2026-09-12','2026-09-12')", []).unwrap();
        db
    }

    #[test]
    fn archive_roundtrip_preserves_content_states_and_rebuilds_search() {
        let source = fixture();
        let archive = source.export_library_backup().unwrap();
        let mut target = database();
        assert_eq!(target.restore_library_backup(&archive).unwrap().entries, 1);
        let result: String = target
            .conn
            .query_row("SELECT content_text FROM entry_contents", [], |r| r.get(0))
            .unwrap();
        assert_eq!(result, "保留缩进\n  archive details");
        assert_eq!(
            target
                .conn
                .query_row("SELECT is_starred FROM entry_states", [], |r| r.get::<_, i64>(0))
                .unwrap(),
            1
        );
        assert_eq!(
            target
                .conn
                .query_row(
                    "SELECT count(*) FROM entry_search WHERE entry_search MATCH 'archive'",
                    [],
                    |r| r.get::<_, i64>(0)
                )
                .unwrap(),
            1
        );
        let reexport: Archive =
            serde_json::from_str(&target.export_library_backup().unwrap()).unwrap();
        let original: Archive = serde_json::from_str(&archive).unwrap();
        assert_eq!(reexport.tables_sha256, original.tables_sha256);
    }

    #[test]
    fn existing_library_is_unchanged_after_rejected_restore() {
        let mut db = fixture();
        let backup = db.export_library_backup().unwrap();
        assert!(
            db.restore_library_backup(&backup).unwrap_err().to_string().contains("empty library")
        );
        assert_eq!(
            db.conn.query_row("SELECT count(*) FROM entries", [], |r| r.get::<_, i64>(0)).unwrap(),
            1
        );
    }

    #[test]
    fn corrupt_unknown_or_broken_relationships_roll_back_every_insert() {
        for fault in ["checksum", "version", "table", "foreign_key", "type", "columns", "duplicate"]
        {
            let mut archive: Archive =
                serde_json::from_str(&fixture().export_library_backup().unwrap()).unwrap();
            match fault {
                "checksum" => archive.tables[3].rows[0][4] = Value::from("tampered title"),
                "version" => archive.version = 999,
                "table" => archive.tables[0].name = "sqlite_master".into(),
                "foreign_key" => archive.tables[4].rows[0][0] = Value::from("missing entry"),
                "type" => archive.tables[5].rows[0][1] = Value::from("not a boolean"),
                "columns" => archive.tables[5].columns[0] = "arbitrary".into(),
                "duplicate" => archive.tables[5].columns[0] = "is_read".into(),
                _ => unreachable!(),
            }
            if fault != "checksum" {
                archive.tables_sha256 =
                    format!("{:x}", Sha256::digest(encode(&archive.tables).unwrap()));
            }
            let mut target = database();
            assert!(target.restore_library_backup(&encode(&archive).unwrap()).is_err(), "{fault}");
            assert_eq!(
                target
                    .conn
                    .query_row("SELECT count(*) FROM entries", [], |r| r.get::<_, i64>(0))
                    .unwrap(),
                0,
                "{fault}"
            );
        }
    }
}
