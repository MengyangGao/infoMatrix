//! One refresh and notification pipeline for native FFI and the optional HTTP server.
use crate::{SharedApiError, notification_pipeline::process_refresh_notifications};
use chrono::Utc;
use fetcher::{FetchError, FetchOutcome, FetchRequest, FetchService, ReqwestFeedClient};
use models::NewFeed;
use notifications::{RefreshAttempt, RefreshReason, compute_next_refresh_at};
use serde::Serialize;
use storage::Storage;

pub struct RefreshOptions<'a> {
    pub timeout_secs: u64,
    pub user_agent: &'a str,
}
#[derive(Debug, Serialize)]
pub struct FeedRefreshResult {
    pub feed_id: String,
    pub status: String,
    pub fetched_http_status: u16,
    pub item_count: usize,
    pub notification_count: usize,
    pub suppressed_notification_count: usize,
}
#[derive(Debug, Serialize)]
pub struct FeedRefreshFailure {
    pub feed_id: String,
    pub message: String,
}
pub async fn refresh_feed(
    options: &RefreshOptions<'_>,
    storage: &mut Storage,
    feed_id: &str,
    reason: RefreshReason,
) -> Result<FeedRefreshResult, SharedApiError> {
    let feed = storage.get_feed(feed_id)?;
    let feed_url = feed.feed_url.clone();
    let started_at = Utc::now();

    let client = ReqwestFeedClient::new(options.timeout_secs, options.user_agent)
        .map_err(|err| SharedApiError::Internal(err.to_string()))?;
    let service = FetchService::new(client);
    let request =
        FetchRequest { url: feed_url.clone(), etag: feed.etag, last_modified: feed.last_modified };

    let outcome = match service.fetch_and_parse(feed_id, &request).await {
        Ok(outcome) => outcome,
        Err(err) => {
            let (http_status, error_message, api_error) = match err {
                FetchError::UnexpectedStatus(status) => (
                    status,
                    format!("feed fetch returned HTTP {status}"),
                    SharedApiError::BadRequest(format!("feed refresh failed: HTTP {status}")),
                ),
                FetchError::Parse(message) => (
                    422,
                    format!("feed parse failed: {message}"),
                    SharedApiError::BadRequest(format!("feed refresh parse failed: {message}")),
                ),
                FetchError::Network(message) => (
                    599,
                    format!("feed network error: {message}"),
                    SharedApiError::Internal(format!("feed refresh network error: {message}")),
                ),
            };
            let _ = storage.record_fetch_result(
                feed_id,
                http_status,
                None,
                None,
                0,
                Some(&error_message),
            );
            if let Ok(updated_feed) = storage.get_feed(feed_id) {
                let finished_at = Utc::now();
                let next_attempt_at = compute_next_refresh_at(
                    finished_at,
                    reason,
                    updated_feed.health_state,
                    updated_feed.failure_count as u32,
                    feed_id,
                );
                let _ = storage.record_refresh_attempt(&RefreshAttempt {
                    feed_id: feed_id.to_owned(),
                    reason,
                    started_at,
                    finished_at,
                    http_status: Some(http_status),
                    success: false,
                    item_count: 0,
                    error_message: Some(error_message.clone()),
                    next_attempt_at: Some(next_attempt_at),
                });
            }
            return Err(api_error);
        }
    };

    match outcome {
        FetchOutcome::NotModified(response) => {
            storage.record_fetch_result(
                feed_id,
                response.status,
                response.etag.as_deref(),
                response.last_modified.as_deref(),
                response.duration_ms,
                None,
            )?;
            let updated_feed = storage.get_feed(feed_id)?;
            let finished_at = Utc::now();
            let next_attempt_at = compute_next_refresh_at(
                finished_at,
                reason,
                updated_feed.health_state,
                updated_feed.failure_count as u32,
                feed_id,
            );
            storage.record_refresh_attempt(&RefreshAttempt {
                feed_id: feed_id.to_owned(),
                reason,
                started_at,
                finished_at,
                http_status: Some(response.status),
                success: true,
                item_count: 0,
                error_message: None,
                next_attempt_at: Some(next_attempt_at),
            })?;

            Ok(FeedRefreshResult {
                feed_id: feed_id.to_owned(),
                status: "not_modified".to_owned(),
                fetched_http_status: response.status,
                item_count: 0,
                notification_count: 0,
                suppressed_notification_count: 0,
            })
        }
        FetchOutcome::Updated { response, parsed } => {
            storage.upsert_items(&parsed.items)?;
            storage.upsert_feed(&NewFeed {
                feed_url: feed_url.clone(),
                site_url: parsed.site_url,
                title: feed.title.clone().or(parsed.title),
                feed_type: parsed.feed_type,
            })?;

            storage.record_fetch_result(
                feed_id,
                response.status,
                response.etag.as_deref(),
                response.last_modified.as_deref(),
                response.duration_ms,
                None,
            )?;
            let notification_result =
                process_refresh_notifications(storage, feed_id, &parsed.items)?;
            let updated_feed = storage.get_feed(feed_id)?;
            let finished_at = Utc::now();
            let next_attempt_at = compute_next_refresh_at(
                finished_at,
                reason,
                updated_feed.health_state,
                updated_feed.failure_count as u32,
                feed_id,
            );
            storage.record_refresh_attempt(&RefreshAttempt {
                feed_id: feed_id.to_owned(),
                reason,
                started_at,
                finished_at,
                http_status: Some(response.status),
                success: true,
                item_count: parsed.items.len(),
                error_message: None,
                next_attempt_at: Some(next_attempt_at),
            })?;

            Ok(FeedRefreshResult {
                feed_id: feed_id.to_owned(),
                status: "updated".to_owned(),
                fetched_http_status: response.status,
                item_count: parsed.items.len(),
                notification_count: notification_result.sent_count,
                suppressed_notification_count: notification_result.suppressed_count,
            })
        }
    }
}
