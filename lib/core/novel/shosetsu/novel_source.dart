// Dart port of app.shosetsu.lib.Extension (kotlin-lib) — the "provider"
// interface every Shosetsu source implements.

import 'filters.dart';
import 'models.dart';

/// A page of novels a source can list (e.g. "Latest", "Popular").
class Listing {
  Listing({
    required this.name,
    required this.isIncrementing,
    required Future<List<NovelInfo>> Function(int page, Map<int, Object?> data)
        loader,
    this.startIndex = 1,
  }) : _loader = loader;

  final String name;

  /// Whether more pages can be loaded by scrolling.
  final bool isIncrementing;
  final int startIndex;
  final Future<List<NovelInfo>> Function(int page, Map<int, Object?> data)
      _loader;

  /// Loads [page]. Non-incrementing listings return `[]` after the first
  /// page, the same as Shosetsu's `RemoteCatalogueDataSource`.
  Future<List<NovelInfo>> load({int? page, Map<int, Object?>? filters}) {
    final p = page ?? startIndex;
    if (!isIncrementing && p > startIndex) return Future.value(const []);
    return _loader(p, {...?filters, kPageIndex: p});
  }
}

/// A novel website. Equivalent of a Shosetsu extension.
abstract class NovelSource {
  /// Unique id (same id as the Shosetsu extension).
  int get id;
  String get name;

  /// Site URL, without a trailing slash.
  String get baseUrl;
  String get imageUrl;

  /// ISO 639-1 code of the content (e.g. `en`, `ar`, `pt`).
  String get language;

  bool get hasSearch => true;
  bool get isSearchIncrementing => true;

  /// If true, the site is protected by Cloudflare and you will probably need a
  /// WebView to obtain the `cf_clearance` cookie (see [SourceHttp.cookieProvider]).
  bool get hasCloudflare => false;

  /// Format of [getPassage] output.
  ChapterType get chapterType => ChapterType.string;

  /// First page index (1 by default, like Shosetsu).
  int get startIndex => 1;

  /// Pages that can be browsed without a query.
  List<Listing> get listings;

  /// Filters shown next to the search bar.
  List<Filter> get searchFilters => const [];

  /// Per-source settings.
  List<Filter> get settings => const [];

  /// Applies a setting value.
  void updateSetting(int id, Object? value) {}

  /// Searches for [query] on [page]. [filters] are values keyed by filter id
  /// (see [defaultFilterValues]).
  Future<List<NovelInfo>> search(
    String query, {
    int? page,
    Map<int, Object?>? filters,
  });

  /// Loads the full information of a novel, optionally with its chapters.
  /// [novelUrl] is the shrunk link from [NovelInfo.link].
  Future<NovelInfo> parseNovel(String novelUrl, {bool loadChapters = true});

  /// Loads the content of a chapter in [chapterType] format.
  /// [chapterUrl] is the shrunk link from [NovelChapter.link].
  Future<String> getPassage(String chapterUrl);

  /// Turns a shrunk link into a full URL.
  String expandUrl(String url, UrlType type);

  /// Turns a full URL into a shrunk link.
  String shrinkUrl(String url, UrlType type);
}
