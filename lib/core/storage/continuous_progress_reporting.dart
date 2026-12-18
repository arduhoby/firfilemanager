/// Optional capability marker (AGENTS.md §7) for providers whose transfers
/// report progress continuously while bytes flow: at least one update per
/// chunk read or written, with no long silent phase.
///
/// The operation engine treats a long silence from a transfer between two
/// such endpoints as a stall and fails that file with a timeout instead of
/// waiting forever.
///
/// Only declare it when it is true. Providers that buffer a whole file and
/// upload it in one request (OneDrive, Dropbox, Google Drive simple upload),
/// FTP (`uploadFile` has no progress callback) and WebDAV (silent while the
/// server finishes a PUT or MOVE) must not implement it, or a healthy but
/// silent transfer would be cancelled.
abstract interface class ContinuousProgressReporting {}
