/// Optional capability marker for providers whose read/write/copy calls may
/// safely run concurrently against independent files of the same provider
/// instance.
///
/// Stateless transports (local disk, HTTP-based WebDAV and cloud APIs) opt in
/// with an honest limit. Stateful session protocols (FTP, SMB, and staging
/// wrappers such as the multipart provider) deliberately do not implement
/// this marker, so the transfer layer keeps their proven serial path intact
/// instead of corrupting shared session state (AGENTS.md §2.4).
abstract interface class ParallelTransferCapable {
  /// Maximum number of concurrent file-level transfers one provider instance
  /// tolerates without breaking session state or tripping provider rate
  /// limits. Values below 1 are treated as 1.
  int get maxConcurrentLeafTransfers;
}
