import 'dart:convert';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;

import '../../shared/constants/app_constants.dart';
import 'shosetsu/shosetsu.dart';

/// An online novel catalog the app can browse.
///
/// [key] is the app's source id: it is the `sourceId` used by the browse
/// notifier and the prefix of every novel / chapter id from this source
/// (`<key>-<base64url(link)>`), so ids must never change once shipped.
class OnlineNovelSource {
  const OnlineNovelSource({
    required this.key,
    required this.label,
    required this.source,
    this.categoryGenres = const {},
    this.categoryKeywords = const {},
  });

  final String key;
  final String label;
  final NovelSource source;

  /// Browse category (an `AppConstants.filter*` value) -> name of the
  /// matching checkbox in the source's "Genres" filter.
  final Map<String, String> categoryGenres;

  /// Categories the site has no genre for, searched by title instead.
  final Map<String, String> categoryKeywords;

  String get language => source.language;
  bool get isRtl => language == 'ar';

  /// App id of the novel or chapter at the shrunk [link].
  String idFor(String link) =>
      '$key-${base64Url.encode(utf8.encode(link)).replaceAll('=', '')}';

  /// Shrunk link stored in an [idFor] id.
  String linkOf(String id) => utf8.decode(
    base64Url.decode(base64Url.normalize(id.substring(key.length + 1))),
  );

  bool owns(String id) => id.startsWith('$key-');

  /// Loads one page of [category] (`AppConstants.filterAll` for the plain
  /// listing), narrowed by [query] when it is not empty.
  Future<List<NovelInfo>> load({
    required int page,
    String query = '',
    String category = AppConstants.filterAll,
  }) {
    final genre = categoryGenres[category];
    final text = query.isNotEmpty ? query : (categoryKeywords[category] ?? '');
    if (genre == null && text.isEmpty) {
      return source.listings.first.load(page: page);
    }
    final filters = <int, Object?>{};
    for (final f in source.searchFilters) {
      if (f is DropdownFilter && f.name == 'Order by' && text.isEmpty) {
        // Genre pages without a query: newest first, like the listing.
        final latest = f.choices.indexOf('Latest');
        if (latest >= 0) filters[f.id] = latest;
      }
      if (f is FilterGroup && f.name == 'Genres' && genre != null) {
        for (final g in f.filters) {
          if (g is CheckboxFilter && g.name == genre) filters[g.id] = true;
        }
      }
    }
    return source.search(text, page: page, filters: filters);
  }
}

/// The online catalogs, English first (the default).
final List<OnlineNovelSource> onlineNovelSources = [
  // Neither site has a "Revenge" genre: it is a title search instead.
  OnlineNovelSource(
    key: 'lnheaven',
    label: 'English',
    source: lightNovelHeaven,
    categoryGenres: {
      AppConstants.filterDramatic: 'Drama',
      AppConstants.filterDrama: 'Drama',
      AppConstants.filterLove: 'Romance',
      AppConstants.filterRomantic: 'Romance',
      AppConstants.filterMystery: 'Mystery',
    },
    categoryKeywords: {AppConstants.filterRevenge: 'revenge'},
  ),
  OnlineNovelSource(
    key: 'arnovel',
    label: 'العربية',
    source: arNovel,
    categoryGenres: {
      AppConstants.filterDramatic: 'دراما',
      AppConstants.filterDrama: 'دراما',
      AppConstants.filterLove: 'رومنسي',
      AppConstants.filterRomantic: 'رومنسي',
      AppConstants.filterMystery: 'غموض',
    },
    categoryKeywords: {AppConstants.filterRevenge: 'انتقام'},
  ),
];

OnlineNovelSource? onlineSourceByKey(String key) {
  for (final s in onlineNovelSources) {
    if (s.key == key) return s;
  }
  return null;
}

/// The online source that produced the novel or chapter [id], if any.
OnlineNovelSource? onlineSourceOf(String id) {
  for (final s in onlineNovelSources) {
    if (s.owns(id)) return s;
  }
  return null;
}

const _months = {
  'january': 1, 'february': 2, 'march': 3, 'april': 4, 'may': 5, 'june': 6,
  'july': 7, 'august': 8, 'september': 9, 'october': 10, 'november': 11,
  'december': 12,
};

/// Parses a Madara release date: `January 23, 2022` (English sites) or
/// `02/10/2025` (day/month/year, ArNovel). Returns null when unknown.
DateTime? parseReleaseDate(String text) {
  final value = text.trim();
  final named = RegExp(r'^([A-Za-z]+)\s+(\d{1,2}),\s*(\d{4})$').firstMatch(value);
  if (named != null) {
    final month = _months[named.group(1)!.toLowerCase()];
    if (month == null) return null;
    return DateTime(int.parse(named.group(3)!), month, int.parse(named.group(2)!));
  }
  final numeric = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})$').firstMatch(value);
  if (numeric != null) {
    return DateTime(
      int.parse(numeric.group(3)!),
      int.parse(numeric.group(2)!),
      int.parse(numeric.group(1)!),
    );
  }
  return DateTime.tryParse(value);
}

/// Turns the HTML page from [NovelSource.getPassage] into plain text, one
/// paragraph per block, separated by blank lines. The `<h1>` chapter title
/// the Madara port adds is dropped (the reader shows its own title).
String passageToText(String page) {
  final doc = html.parse(page);
  final root = doc.body ?? doc.documentElement;
  if (root == null) return '';
  for (final node in root.querySelectorAll(
    'script, style, noscript, iframe, ins, h1, .code-block, [hidden]',
  )) {
    node.remove();
  }
  for (final node in root.querySelectorAll('br')) {
    node.replaceWith(dom.Text('\n'));
  }
  for (final node in root.querySelectorAll(
    'p, div, h2, h3, h4, h5, h6, li, blockquote, tr, hr',
  )) {
    node.nodes.add(dom.Text('\n'));
  }
  return root.text
      .replaceAll(' ', ' ')
      .split(RegExp(r'[\r\n]+'))
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .join('\n\n');
}
