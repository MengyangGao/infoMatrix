use parser::parse_feed;

const RSS: &[u8] = br#"<rss version="2.0"><channel><title>Feed</title><link>https://example.com</link><description>Test</description><item><guid>1</guid><title>News</title><description><![CDATA[<p>A &amp; B, 2 &lt; 3</p><script>alert(1)</script>]]></description></item></channel></rss>"#;

#[test]
fn guid_identity_is_scoped_to_subscription() {
    let a = parse_feed("feed-a", RSS, None).unwrap();
    let b = parse_feed("feed-b", RSS, None).unwrap();
    assert_ne!(a.items[0].id, b.items[0].id);
    assert_eq!(a.items[0].id, parse_feed("feed-a", RSS, None).unwrap().items[0].id);
}

#[test]
fn incorrect_mime_hint_does_not_override_real_feed_format() {
    assert_eq!(parse_feed("a", RSS, Some("application/atom+xml")).unwrap().items.len(), 1);
}

#[test]
fn markup_is_sanitized_and_entities_remain_readable() {
    let parsed = parse_feed("a", RSS, None).unwrap();
    assert_eq!(parsed.items[0].content_text.as_deref(), Some("A & B, 2 < 3"));
    assert!(!parsed.items[0].content_html.as_ref().unwrap().contains("script"));
}

#[test]
fn empty_guids_fall_back_to_distinct_item_urls() {
    let body = br#"<rss version="2.0"><channel><title>Feed</title><link>https://example.com</link><description>x</description><item><guid></guid><link>https://example.com/a</link></item><item><guid> </guid><link>https://example.com/b</link></item></channel></rss>"#;
    let items = parse_feed("a", body, None).unwrap().items;
    assert!(items.iter().all(|item| item.external_item_id.is_none()));
    assert_ne!(items[0].id, items[1].id);
}

#[test]
fn textual_json_feed_edits_update_content_fingerprint() {
    let first = br#"{"version":"https://jsonfeed.org/version/1.1","items":[{"id":"a","title":"Title","content_text":"first"}]}"#;
    let second = String::from_utf8(first.to_vec()).unwrap().replace("first", "second");
    let a = parse_feed("a", first, None).unwrap().items.remove(0);
    let b = parse_feed("a", second.as_bytes(), None).unwrap().items.remove(0);
    assert_eq!(a.id, b.id);
    assert_ne!(a.raw_hash, b.raw_hash);
}
