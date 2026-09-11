use fetcher::{FetchError, FetchOutcome, FetchRequest, FetchService, ReqwestFeedClient};
use models::FeedType;
use serde::{Deserialize, Serialize};
use shared_api::constants::{DEFAULT_TIMEOUT_SECS, USER_AGENT};
use storage::Storage;

#[derive(Debug, Deserialize)]
pub struct RefreshInput {
    pub db_path: Option<String>,
    pub feed_id: String,
}

#[derive(Debug, Deserialize)]
pub struct RefreshDueInput {
    pub db_path: Option<String>,
    pub limit: Option<usize>,
}

pub use shared_api::refresh::FeedRefreshResult as RefreshOutput;

#[derive(Debug, Serialize)]
pub struct RefreshDueOutput {
    pub failed_count: usize,
    pub errors: Vec<shared_api::refresh::FeedRefreshFailure>,
    pub refreshed_count: usize,
    pub total_item_count: usize,
}

#[derive(Debug)]
pub struct DirectFeedProbe {
    pub response: fetcher::FetchResponse,
    pub parsed: parser::ParsedFeed,
}

pub fn refresh_feed_with_runtime(
    runtime: &tokio::runtime::Runtime,
    storage: &mut Storage,
    feed_id: &str,
) -> Result<RefreshOutput, String> {
    runtime
        .block_on(shared_api::refresh::refresh_feed(
            &shared_api::refresh::RefreshOptions {
                timeout_secs: DEFAULT_TIMEOUT_SECS,
                user_agent: USER_AGENT,
            },
            storage,
            feed_id,
            notifications::RefreshReason::Manual,
        ))
        .map_err(|error| error.to_string())
}

pub fn probe_direct_feed(
    runtime: &tokio::runtime::Runtime,
    candidate_url: &url::Url,
) -> Result<Option<DirectFeedProbe>, String> {
    let client = ReqwestFeedClient::new(DEFAULT_TIMEOUT_SECS, USER_AGENT)
        .map_err(|err| format!("failed to initialize fetch client: {err}"))?;
    let service = FetchService::new(client);
    let request = FetchRequest { url: candidate_url.clone(), etag: None, last_modified: None };

    let outcome = match runtime.block_on(service.fetch_and_parse("ffi_direct_probe", &request)) {
        Ok(outcome) => outcome,
        Err(FetchError::Parse(_)) => return Ok(None),
        Err(FetchError::UnexpectedStatus(status)) if status >= 400 => return Ok(None),
        Err(err) => return Err(err.to_string()),
    };

    match outcome {
        FetchOutcome::NotModified(_) => Ok(None),
        FetchOutcome::Updated { response, parsed } => {
            if parsed.feed_type == FeedType::Unknown {
                return Ok(None);
            }
            Ok(Some(DirectFeedProbe { response, parsed }))
        }
    }
}
