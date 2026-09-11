use crate::SharedApiError;
use std::path::Path;

/// Reuse an existing database; new desktop installs use the OS application-data directory.
pub fn default_db_path() -> Result<String, SharedApiError> {
    if let Ok(value) = std::env::var("INFOMATRIX_DB_PATH") {
        if !value.trim().is_empty() {
            return Ok(value);
        }
    }
    let base = directories::BaseDirs::new().ok_or_else(|| {
        SharedApiError::Internal(
            "No application-data directory is available; provide an explicit database path".into(),
        )
    })?;
    let legacy = base.home_dir().join(".infomatrix/infomatrix.db");
    if legacy.is_file() {
        return Ok(legacy.to_string_lossy().into_owned());
    }
    Ok(base.data_local_dir().join("InfoMatrix/infomatrix.db").to_string_lossy().into_owned())
}

pub fn ensure_parent_dir(path: &str) -> Result<(), SharedApiError> {
    if path.trim().is_empty() {
        return Err(SharedApiError::BadRequest("database path is empty".into()));
    }
    if let Some(parent) = Path::new(path).parent().filter(|p| !p.as_os_str().is_empty()) {
        std::fs::create_dir_all(parent)?;
    }
    Ok(())
}
