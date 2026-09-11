use notifications::RefreshReason;
use storage::Storage;
use tracing::{info, warn};

use crate::config::AppContext;
use crate::error::ApiError;
use crate::services::icon::spawn_background_icon_refresh;
use crate::state::open_storage;
use crate::views::{RefreshDueResponse, RefreshResponse};

pub(crate) async fn refresh_due_feeds_once(
    context: &AppContext,
    limit: usize,
    reason: RefreshReason,
) -> Result<RefreshDueResponse, ApiError> {
    let mut storage = open_storage(context)?;
    let due_feeds = storage.list_due_feeds(limit)?;
    let mut results = Vec::with_capacity(due_feeds.len());
    let mut total_item_count = 0usize;
    let mut errors = Vec::new();

    for feed in due_feeds {
        match refresh_feed_by_id(context, &mut storage, &feed.id, reason).await {
            Ok(result) => {
                total_item_count = total_item_count.saturating_add(result.item_count);
                results.push(result);
            }
            Err(error) => errors.push(shared_api::refresh::FeedRefreshFailure {
                feed_id: feed.id,
                message: error.to_string(),
            }),
        }
    }

    Ok(RefreshDueResponse {
        refreshed_count: results.len(),
        total_item_count,
        failed_count: errors.len(),
        errors,
        results,
    })
}

pub(crate) async fn refresh_feed_by_id(
    context: &AppContext,
    storage: &mut Storage,
    feed_id: &str,
    reason: RefreshReason,
) -> Result<RefreshResponse, ApiError> {
    let result = shared_api::refresh::refresh_feed(
        &shared_api::refresh::RefreshOptions {
            timeout_secs: context.timeout_secs,
            user_agent: &context.user_agent,
        },
        storage,
        feed_id,
        reason,
    )
    .await?;
    if result.status == "updated" {
        let feed = storage.get_feed(feed_id)?;
        if let Some(site_url) = feed.site_url {
            spawn_background_icon_refresh(context.clone(), feed_id.to_owned(), site_url);
        }
    }
    Ok(result)
}

pub(crate) fn background_refresh_limit() -> usize {
    std::env::var("INFOMATRIX_BACKGROUND_REFRESH_LIMIT")
        .ok()
        .and_then(|value| value.parse::<usize>().ok())
        .unwrap_or(20)
        .clamp(1, 100)
}

pub(crate) fn spawn_background_refresh_task(context: AppContext) {
    tokio::spawn(async move {
        let limit = background_refresh_limit();
        let globals = open_storage(&context)
            .ok()
            .and_then(|storage| storage.get_global_notification_settings().ok());
        let Some(settings) = globals else {
            warn!("background refresh settings unavailable");
            return;
        };
        if !settings.background_refresh_enabled {
            info!("background refresh disabled");
            return;
        }
        let interval = std::time::Duration::from_secs(
            settings.background_refresh_interval_minutes.max(1) as u64 * 60,
        );

        if let Err(err) = refresh_due_feeds_once(&context, limit, RefreshReason::CatchUp).await {
            warn!(error = %err, "background catch-up refresh failed");
        }

        let mut ticker = tokio::time::interval(interval);
        ticker.tick().await;

        loop {
            ticker.tick().await;
            match refresh_due_feeds_once(&context, limit, RefreshReason::Periodic).await {
                Ok(result) => {
                    if result.refreshed_count > 0 {
                        info!(
                            refreshed_count = result.refreshed_count,
                            total_item_count = result.total_item_count,
                            "background refresh completed"
                        );
                    }
                }
                Err(err) => {
                    warn!(error = %err, "background refresh failed");
                }
            }
        }
    });
}
