//! Shared code for `yaap-bridge` (run by Claude Code's hooks) and
//! `yaap-dev-app` (a terminal stand-in for the Yaap app).
//!
//! The rules here are the reference for the native apps: the macOS and
//! Windows apps follow `protocol` and `cards` exactly. See protocol/README.md.

pub mod cards;
pub mod host;
pub mod paths;
pub mod protocol;
pub mod session;
pub mod transport;

/// Milliseconds since the Unix epoch.
pub fn now_ms() -> u64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_millis() as u64)
        .unwrap_or(0)
}
