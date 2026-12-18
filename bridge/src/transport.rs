//! One JSON object per line over a local socket.

use serde_json::Value;
use std::io::{self, BufRead, BufReader, Write};
use std::path::Path;

#[cfg(unix)]
pub type Stream = std::os::unix::net::UnixStream;

#[cfg(unix)]
pub fn connect(path: &Path) -> io::Result<Stream> {
    Stream::connect(path)
}

/// Windows: named pipes arrive in Phase 4. Until then, never connect, so
/// Claude Code shows its own prompt.
#[cfg(not(unix))]
pub struct Stream;

#[cfg(not(unix))]
impl io::Read for Stream {
    fn read(&mut self, _: &mut [u8]) -> io::Result<usize> {
        Ok(0)
    }
}

#[cfg(not(unix))]
impl io::Write for Stream {
    fn write(&mut self, _: &[u8]) -> io::Result<usize> {
        Err(io::Error::new(io::ErrorKind::Unsupported, "not yet"))
    }
    fn flush(&mut self) -> io::Result<()> {
        Ok(())
    }
}

#[cfg(not(unix))]
pub fn connect(_: &Path) -> io::Result<Stream> {
    Err(io::Error::new(io::ErrorKind::Unsupported, "named pipes arrive in Phase 4"))
}

/// Writes one message as a single line.
pub fn send<W: Write>(stream: &mut W, message: &Value) -> io::Result<()> {
    let mut line = serde_json::to_vec(message).map_err(io::Error::other)?;
    line.push(b'\n');
    stream.write_all(&line)?;
    stream.flush()
}

/// Reads one line; `None` at end of stream or on error.
pub fn read_line<R: io::Read>(stream: R) -> Option<String> {
    let mut line = String::new();
    match BufReader::new(stream).read_line(&mut line) {
        Ok(0) | Err(_) => None,
        Ok(_) => Some(line),
    }
}
