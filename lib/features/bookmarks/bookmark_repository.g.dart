// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'bookmark_repository.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(BookmarkRepository)
final bookmarkRepositoryProvider = BookmarkRepositoryProvider._();

final class BookmarkRepositoryProvider
    extends $NotifierProvider<BookmarkRepository, List<Bookmark>> {
  BookmarkRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'bookmarkRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$bookmarkRepositoryHash();

  @$internal
  @override
  BookmarkRepository create() => BookmarkRepository();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(List<Bookmark> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<List<Bookmark>>(value),
    );
  }
}

String _$bookmarkRepositoryHash() =>
    r'01bb48f62898e8991c402404fecb91101c7a16ac';

abstract class _$BookmarkRepository extends $Notifier<List<Bookmark>> {
  List<Bookmark> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<List<Bookmark>, List<Bookmark>>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<List<Bookmark>, List<Bookmark>>,
              List<Bookmark>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
