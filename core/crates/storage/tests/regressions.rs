use models::{
    EntryKind, EntrySource, EntrySourceKind, FeedType, ItemStatePatch, NewEntry, NewFeed,
    NormalizedItem,
};
use storage::{Storage, SyncEventRecord};
use url::Url;

fn database() -> Storage {
    let db = Storage::open_in_memory().unwrap();
    db.migrate().unwrap();
    db
}
fn note(id: &str) -> NewEntry {
    NewEntry {
        id: Some(id.into()),
        kind: EntryKind::Note,
        source: EntrySource {
            source_kind: EntrySourceKind::Manual,
            source_id: None,
            source_url: None,
            source_title: None,
        },
        external_item_id: None,
        canonical_url: None,
        title: "Notebook".into(),
        author: None,
        summary: None,
        content_html: None,
        content_text: Some("Local notes".into()),
        published_at: None,
        updated_at: None,
        raw_hash: "test".into(),
        dedup_reason: None,
        duplicate_of_entry_id: None,
    }
}
fn events(db: &Storage) -> Vec<SyncEventRecord> {
    db.list_pending_sync_events(100)
        .unwrap()
        .into_iter()
        .map(|e| SyncEventRecord {
            id: e.id,
            entity_type: e.entity_type,
            entity_id: e.entity_id,
            event_type: e.event_type,
            payload_json: e.payload_json,
            created_at: e.created_at,
        })
        .collect()
}
fn feed(db: &Storage, path: &str) -> String {
    db.upsert_feed(&NewFeed {
        feed_url: Url::parse(&format!("https://example.com/{path}")).unwrap(),
        site_url: None,
        title: None,
        feed_type: FeedType::Rss,
    })
    .unwrap()
}
fn item(feed_id: &str, id: &str) -> NormalizedItem {
    NormalizedItem {
        id: id.into(),
        source_feed_id: feed_id.into(),
        external_item_id: Some("1".into()),
        canonical_url: None,
        title: "Article".into(),
        author: None,
        summary: Some("Teaser".into()),
        content_html: None,
        content_text: Some("Teaser".into()),
        published_at: None,
        updated_at: None,
        raw_hash: "first".into(),
        dedup_reason: None,
        duplicate_of_item_id: None,
    }
}

#[test]
fn legacy_article_identity_state_and_extracted_content_survive_refresh() {
    let mut db = database();
    let a = feed(&db, "a");
    let b = feed(&db, "b");
    db.upsert_items(&[item(&a, "itm_legacy")]).unwrap();
    db.patch_item_state(
        "itm_legacy",
        &ItemStatePatch { is_starred: Some(true), ..Default::default() },
    )
    .unwrap();
    db.upsert_item_content(
        "itm_legacy",
        Some("<p>Full archival text</p>"),
        Some("Full archival text"),
    )
    .unwrap();
    let mut updated = item(&a, "itm_scoped");
    updated.title = "Revised".into();
    updated.raw_hash = "new".into();
    db.upsert_items(&[updated, item(&b, "itm_second_feed")]).unwrap();
    let detail = db.get_item_detail("itm_legacy").unwrap();
    assert_eq!(detail.title, "Revised");
    assert!(detail.is_starred);
    assert_eq!(detail.content_text.as_deref(), Some("Full archival text"));
    assert_eq!(db.list_items_for_feed(&a, 10, None).unwrap().len(), 1);
    assert_eq!(db.list_items_for_feed(&b, 10, None).unwrap().len(), 1);
    assert_eq!(db.list_items_for_feed(&a, 10, Some("archival")).unwrap().len(), 1);
}

#[test]
fn an_article_cannot_overwrite_another_subscription_by_id() {
    let mut db = database();
    let a = feed(&db, "a");
    let b = feed(&db, "b");
    db.upsert_items(&[item(&a, "shared")]).unwrap();
    assert!(db.upsert_items(&[item(&b, "shared")]).is_err());
    assert_eq!(db.list_items_for_feed(&a, 10, None).unwrap().len(), 1);
}

#[test]
fn sync_receipts_make_replay_and_deletion_idempotent() {
    let mut source = database();
    let mut target = database();
    source.upsert_entries(&[note("note")]).unwrap();
    source
        .patch_item_state("note", &ItemStatePatch { is_starred: Some(true), ..Default::default() })
        .unwrap();
    let batch = events(&source);
    assert_eq!(target.apply_sync_events(&batch).unwrap(), 2);
    assert_eq!(target.apply_sync_events(&batch).unwrap(), 0);
    assert!(target.get_item_state("note").unwrap().is_starred);
    source.delete_entry("note").unwrap();
    assert_eq!(target.apply_sync_events(&events(&source)).unwrap(), 1);
    assert_eq!(target.apply_sync_events(&events(&source)).unwrap(), 0);
    let mut stale = batch[0].clone();
    stale.id = "late-retry-of-old-content".into();
    assert_eq!(target.apply_sync_events(&[stale]).unwrap(), 0);
    assert!(target.get_item_detail("note").is_err());
}

#[test]
fn failed_remote_event_rolls_back_its_receipt_and_can_be_retried() {
    let mut db = database();
    let state=SyncEventRecord {id:"state".into(),entity_type:"item_state".into(),entity_id:"future-note".into(),event_type:"updated".into(),
        created_at:"2026-01-01T00:00:00Z".into(),payload_json:r#"{"item_id":"future-note","is_read":true,"is_starred":false,"is_saved_for_later":false,"is_archived":false}"#.into()};
    assert!(db.apply_sync_events(std::slice::from_ref(&state)).is_err());
    db.upsert_entries(&[note("future-note")]).unwrap();
    assert_eq!(db.apply_sync_events(&[state]).unwrap(), 1);
    assert!(db.get_item_state("future-note").unwrap().is_read);
}

#[test]
fn migration_is_versioned_and_rejects_newer_databases() {
    let dir = tempfile::tempdir().unwrap();
    let path = dir.path().join("db.sqlite");
    let db = Storage::open(path.to_str().unwrap()).unwrap();
    db.migrate().unwrap();
    db.migrate().unwrap();
    let conn = rusqlite::Connection::open(&path).unwrap();
    assert_eq!(conn.pragma_query_value(None, "user_version", |r| r.get::<_, i64>(0)).unwrap(), 5);
    assert_eq!(
        conn.pragma_query_value(None, "journal_mode", |r| r.get::<_, String>(0)).unwrap(),
        "wal"
    );
    conn.pragma_update(None, "user_version", 99).unwrap();
    assert!(db.migrate().is_err());
}

#[test]
fn note_edit_refreshes_search_and_keeps_user_state() {
    let mut db = database();
    db.upsert_entries(&[note("editable")]).unwrap();
    db.patch_item_state(
        "editable",
        &ItemStatePatch { is_starred: Some(true), ..Default::default() },
    )
    .unwrap();
    let detail =
        db.update_note("editable", "本地资料", "随想支持离线编辑\n保留换行与缩进").unwrap();
    assert!(detail.is_starred);
    assert_eq!(
        db.list_items_global(10, Some("离线"), storage::ItemListFilter::All).unwrap().len(),
        1
    );
    assert!(
        db.list_items_global(10, Some("Local"), storage::ItemListFilter::All).unwrap().is_empty()
    );
    assert!(db.update_note("editable", "Invalid", "  ").is_err());
}

#[test]
fn journal_failure_does_not_leave_a_partial_note_or_state_write() {
    let dir = tempfile::tempdir().unwrap();
    let path = dir.path().join("db.sqlite");
    let mut db = Storage::open(path.to_str().unwrap()).unwrap();
    db.migrate().unwrap();
    db.upsert_entries(&[note("note")]).unwrap();
    let conn = rusqlite::Connection::open(&path).unwrap();
    conn.execute_batch("CREATE TRIGGER fail_sync BEFORE INSERT ON sync_events BEGIN SELECT RAISE(ABORT, 'test journal failure'); END;").unwrap();
    assert!(db.update_note("note", "Should roll back", "Should roll back").is_err());
    assert_eq!(db.get_item_detail("note").unwrap().title, "Notebook");
    assert!(
        db.patch_item_state(
            "note",
            &ItemStatePatch { is_starred: Some(true), ..Default::default() }
        )
        .is_err()
    );
    assert!(!db.get_item_state("note").unwrap().is_starred);
    assert!(db.delete_entry("note").is_err());
    assert!(db.get_item_detail("note").is_ok());
}

// v0.1.5 still used user_version=0. These four SQL files also shipped in that
// tag. Cards imported from older installations can have auto_full_text appended
// instead of in the middle of feeds, even though the active columns are identical.
fn library_v015(path: &std::path::Path, appended_setting: bool) {
    let conn = rusqlite::Connection::open(path).unwrap();
    let init = include_str!("../migrations/0001_init.sql");
    if appended_setting {
        conn.execute_batch(&init.replace("  auto_full_text INTEGER NOT NULL DEFAULT 1,", ""))
            .unwrap();
        conn.execute_batch(
            "ALTER TABLE feeds ADD COLUMN auto_full_text INTEGER NOT NULL DEFAULT 1",
        )
        .unwrap();
    } else {
        conn.execute_batch(init).unwrap();
    }
    conn.execute_batch(include_str!("../migrations/0002_notifications.sql")).unwrap();
    conn.execute_batch(include_str!("../migrations/0003_contract_fixes.sql")).unwrap();
    conn.execute_batch(include_str!("../migrations/0004_refresh_rules.sql")).unwrap();
    conn.execute_batch(
        "INSERT INTO feeds(id,feed_url,feed_type,auto_full_text,etag,created_at,updated_at)
            VALUES('f','https://example.com/feed','rss',0,'old-etag','t1','t1');
         INSERT INTO feed_groups VALUES('g','Research','t1','t1');
         INSERT INTO group_memberships VALUES('m','g','f','t1');
         INSERT INTO entries(id,kind,external_item_id,title,raw_hash,created_at,row_updated_at) VALUES
            ('itm_legacy','article','1','Old article','first','t1','t2'),
            ('itm_normal','article','2','Other article','other','t1','t1'),
            ('note','note',NULL,'Notebook','note','t1','t1');
         INSERT INTO entry_contents(entry_id,content_text,created_at,updated_at) VALUES
            ('itm_legacy','Captured body','t1','t2'),
            ('itm_normal','Original feed body','t1','t1'),
            ('note','施工笔记','t1','t1');
         INSERT INTO entry_sources(id,entry_id,source_kind,source_id,created_at,updated_at) VALUES
            ('src_itm_legacy','itm_legacy','feed','f','t1','t1'),
            ('src_itm_normal','itm_normal','feed','f','t1','t1'),
            ('src_note','note','manual',NULL,'t1','t1');
         INSERT INTO entry_states(entry_id,is_starred,is_read,created_at,updated_at)
            VALUES('itm_legacy',1,1,'t1','t2');
         INSERT INTO items(id,feed_id,title,raw_hash,created_at,row_updated_at)
            VALUES('removed','f','Deleted before upgrade','removed','t1','t1');",
    ).unwrap();
}

#[test]
fn v015_captures_survive_upgrade_and_refresh_while_feed_text_still_updates() {
    let dir = tempfile::tempdir().unwrap();
    let path = dir.path().join("reader.sqlite");
    library_v015(&path, false);
    let mut db = Storage::open(path.to_str().unwrap()).unwrap();
    db.migrate().unwrap();
    db.migrate().unwrap();
    assert!(db.get_item_detail("removed").is_err());
    let mut second = item("f", "itm_normal");
    second.external_item_id = Some("2".into());
    db.upsert_items(&[item("f", "itm_scoped"), second]).unwrap();
    let article = db.get_item_detail("itm_legacy").unwrap();
    assert!(article.is_starred && article.is_read);
    assert_eq!(article.content_text.as_deref(), Some("Captured body"));
    assert_eq!(db.list_items_for_feed("f", 10, Some("Captured")).unwrap().len(), 1);
    assert_eq!(db.get_item_detail("itm_normal").unwrap().content_text.as_deref(), Some("Teaser"));
}

#[test]
fn backup_from_an_incrementally_upgraded_library_restores_on_a_clean_install() {
    let dir = tempfile::tempdir().unwrap();
    let path = dir.path().join("reader.sqlite");
    library_v015(&path, true);
    let db = Storage::open(path.to_str().unwrap()).unwrap();
    db.migrate().unwrap();
    let backup = db.export_library_backup().unwrap();
    let mut target = database();
    let stats = target.restore_library_backup(&backup).unwrap();
    assert_eq!((stats.feeds, stats.groups, stats.entries), (1, 1, 3));
    let subscription = target.get_feed("f").unwrap();
    assert!(!subscription.auto_full_text);
    assert_eq!(subscription.etag.as_deref(), Some("old-etag"));
    assert_eq!(target.list_groups_for_feed("f").unwrap()[0].name, "Research");
    assert_eq!(target.get_item_detail("note").unwrap().content_text.as_deref(), Some("施工笔记"));
    assert!(target.get_item_detail("itm_legacy").unwrap().is_starred);
    assert_eq!(target.list_items_for_feed("f", 10, Some("Captured")).unwrap().len(), 1);
}
