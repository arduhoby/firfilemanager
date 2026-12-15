/// Shared, transport-agnostic helper for "keep fetching pages until the
/// provider stops advertising more". Google Drive, OneDrive and Dropbox all
/// cap a single collection response (≈100–1000 items) and expose a cursor /
/// token / nextLink for the rest; a single call therefore silently truncates
/// large folders. Centralising the loop lets the rule be unit-tested without
/// an authenticated provider.
library;

/// One fetched page: its decoded items and whether the server says more exist.
class PagedResult<T> {
  const PagedResult({required this.items, required this.hasMore});

  final List<T> items;
  final bool hasMore;
}

/// Calls [fetchPage] repeatedly (page numbers start at 0) and concatenates the
/// items until a page reports `hasMore == false`.
///
/// [maxPages] is a safety stop for a misbehaving server that never sets
/// `hasMore = false`; exceeding it throws [StateError] instead of looping
/// forever.
Future<List<T>> collectAllPages<T>(
  Future<PagedResult<T>> Function(int pageNumber) fetchPage, {
  int maxPages = 100000,
}) async {
  final collected = <T>[];
  var pageNumber = 0;
  while (true) {
    if (pageNumber >= maxPages) {
      throw StateError('collectAllPages exceeded $maxPages pages');
    }
    final page = await fetchPage(pageNumber);
    collected.addAll(page.items);
    if (!page.hasMore) break;
    pageNumber++;
  }
  return collected;
}
