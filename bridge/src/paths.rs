//! Where the Yaap app listens.

use std::path::PathBuf;

/// The socket the app listens on. `YAAP_SOCKET` overrides it, for tests and
/// development.
pub fn socket_path() -> Option<PathBuf> {
    if let Some(p) = std::env::var_os("YAAP_SOCKET") {
        if !p.is_empty() {
            return Some(PathBuf::from(p));
        }
    }
    default_socket_path()
}

/// macOS: in the app's Application Support folder, which only you can open.
#[cfg(target_os = "macos")]
fn default_socket_path() -> Option<PathBuf> {
    let home = std::env::var_os("HOME")?;
    Some(PathBuf::from(home).join("Library/Application Support/Yaap/yaap.sock"))
}

/// Linux (development only): the per-user runtime folder.
#[cfg(all(unix, not(target_os = "macos")))]
fn default_socket_path() -> Option<PathBuf> {
    if let Some(dir) = std::env::var_os("XDG_RUNTIME_DIR") {
        if !dir.is_empty() {
            return Some(PathBuf::from(dir).join("yaap/yaap.sock"));
        }
    }
    let home = std::env::var_os("HOME")?;
    Some(PathBuf::from(home).join(".local/state/yaap/yaap.sock"))
}

/// Windows uses a named pipe; that arrives in Phase 4.
#[cfg(not(unix))]
fn default_socket_path() -> Option<PathBuf> {
    None
}
