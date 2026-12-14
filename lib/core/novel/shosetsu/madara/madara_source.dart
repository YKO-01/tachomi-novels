// Dart port of the Shosetsu `Madara.lua` library (v2.9.2, by TechnoJo4 et al.)
// https://gitlab.com/shosetsuorg/extensions/-/blob/dev/lib/Madara.lua
//
// Madara is a WordPress theme used by many novel sites. Each site only
// overrides a few selectors / paths through [MadaraConfig].

import 'package:html/dom.dart';

import '../filters.dart';
import '../html_utils.dart';
import '../http.dart';
import '../models.dart';
import '../novel_source.dart';

/// A genre checkbox. [slug] is the value sent as `genre[]=`; when omitted it
/// is derived from [label] (`"Martial Arts"` -> `"martial-arts"`).
class MadaraGenre {
  const MadaraGenre(this.label, [String? slug]) : _slug = slug;
  final String label;
  final String? _slug;
  String get slug => _slug ?? label.toLowerCase().replaceAll(' ', '-');
}

/// Per-site settings. Field names and defaults are the same as in Madara.lua.
class MadaraConfig {
  const MadaraConfig({
    required this.id,
    required this.name,
    required this.baseUrl,
    required this.imageUrl,
    required this.language,
    this.genres = const [],
    this.latestNovelSel = 'div.col-12.col-md-6',
    this.searchNovelSel = 'div.c-tabs-item__content',
    this.novelListingUrlPath = 'novel',
    this.novelListingUrlSuffix = '',
    this.novelPageTitleSel = 'div.post-title',
    this.shrinkUrlNovel = 'novel',
    this.searchHasOper = false,
    this.hasCloudflare = false,
    this.hasSearch = true,
    this.chaptersOrderReversed = true,
    this.chaptersScriptLoaded = true,
    this.chaptersListSelector = 'li.wp-manga-chapter',
    this.ajaxUsesFormData = false,
    this.ajaxFormDataSel = 'a.wp-manga-action-button',
    this.ajaxFormDataAttr = 'data-post',
    this.ajaxFormDataUrl = '/wp-admin/admin-ajax.php',
    this.ajaxSeriesUrl = 'ajax/chapters/',
    this.isSearchIncrementing = true,
    this.customStyle = '',
  });

  final int id;
  final String name;
  final String baseUrl;
  final String imageUrl;
  final String language;
  final List<MadaraGenre> genres;

  final String latestNovelSel;
  final String searchNovelSel;
  final String novelListingUrlPath;

  /// Some sites use a suffix on the listing query instead of a path.
  final String novelListingUrlSuffix;
  final String novelPageTitleSel;
  final String shrinkUrlNovel;

  /// Whether the AND/OR genre selector is present.
  final bool searchHasOper;
  final bool hasCloudflare;
  final bool hasSearch;
  final bool chaptersOrderReversed;

  /// If true, chapters are fetched with an extra AJAX request.
  final bool chaptersScriptLoaded;
  final String chaptersListSelector;

  /// true  -> POST `baseUrl + ajaxFormDataUrl` (old method)
  /// false -> POST `baseUrl/shrinkUrlNovel/<novel>/ajaxSeriesUrl`
  final bool ajaxUsesFormData;
  final String ajaxFormDataSel;
  final String ajaxFormDataAttr;
  final String ajaxFormDataUrl;
  final String ajaxSeriesUrl;
  final bool isSearchIncrementing;

  /// CSS injected into chapter pages (e.g. RTL support).
  final String customStyle;
}

class MadaraSource extends NovelSource {
  MadaraSource(this.config, {SourceHttp? http})
      : _http = http,
        baseUrl = config.baseUrl.replaceFirst(RegExp(r'/+$'), '') {
    _buildFilters();
  }

  final MadaraConfig config;
  final SourceHttp? _http;
  SourceHttp get http => _http ?? SourceHttp.instance;

  // Filter ids, identical to Madara.lua.
  static const orderByFilterKey = 2;
  static const authorFilterKey = 3;
  static const artistFilterKey = 4;
  static const releaseFilterKey = 5;
  static const statusCompletedKey = 6;
  static const statusOngoingKey = 7;
  static const statusCanceledKey = 8;
  static const statusOnHoldKey = 9;
  static const _orderByChoices = [
    'Relevance', 'Latest', 'A-Z', 'Rating', 'Trending', 'Most Views', 'New',
  ];
  static const _orderByValues = [
    'relevance', 'latest', 'alphabet', 'rating', 'trending', 'views',
    'new-manga',
  ];

  final Map<int, String> _genresMap = {};
  int? _searchOperId;
  late final List<Filter> _filters;

  void _buildFilters() {
    var keyId = 100;
    final genreFilters = <Filter>[];
    for (final g in config.genres) {
      keyId++;
      _genresMap[keyId] = g.slug;
      genreFilters.add(CheckboxFilter(keyId, g.label));
    }
    _filters = [
      const DropdownFilter(orderByFilterKey, 'Order by', _orderByChoices),
      const TextFilter(authorFilterKey, 'Author'),
      const TextFilter(artistFilterKey, 'Artist'),
      const TextFilter(releaseFilterKey, 'Year of Release'),
      const FilterGroup('Status', [
        CheckboxFilter(statusCompletedKey, 'Completed'),
        CheckboxFilter(statusOngoingKey, 'Ongoing'),
        CheckboxFilter(statusCanceledKey, 'Canceled'),
        CheckboxFilter(statusOnHoldKey, 'On Hold'),
      ]),
      FilterGroup('Genres', genreFilters),
      if (config.searchHasOper)
        DropdownFilter(_searchOperId = ++keyId, 'Genres Condition',
            const ['OR (any of selected)', 'AND (all selected)']),
    ];
  }

  // ---------------------------------------------------------------- metadata

  @override
  int get id => config.id;
  @override
  String get name => config.name;
  @override
  final String baseUrl;
  @override
  String get imageUrl => config.imageUrl;
  @override
  String get language => config.language;
  @override
  bool get hasSearch => config.hasSearch;
  @override
  bool get isSearchIncrementing => config.isSearchIncrementing;
  @override
  bool get hasCloudflare => config.hasCloudflare;
  @override
  ChapterType get chapterType => ChapterType.html;
  @override
  List<Filter> get searchFilters => _filters;

  @override
  late final List<Listing> listings = [
    Listing(name: 'Default', isIncrementing: true, loader: (p, _) => latest(p)),
  ];

  // ---------------------------------------------------------------- listing

  Future<List<NovelInfo>> latest(int page) async {
    final url = '$baseUrl/${config.novelListingUrlPath}/page/$page/'
        '?m_orderby=latest${config.novelListingUrlSuffix}';
    return parseList(await http.getDocument(url), search: false);
  }

  /// Builds the search URL. Override to customise.
  String createSearchString(String query, int page, Map<int, Object?> f) {
    String str(int k) => luaUrlEncode(f[k] as String?);
    final sb = StringBuffer('$baseUrl/page/$page/?s=${luaUrlEncode(query)}'
        '&post_type=wp-manga'
        '&author=${str(authorFilterKey)}'
        '&artist=${str(artistFilterKey)}'
        '&release=${str(releaseFilterKey)}');

    final orderBy = f[orderByFilterKey];
    if (orderBy is int && orderBy >= 0 && orderBy < _orderByValues.length) {
      sb.write('&m_orderby=${_orderByValues[orderBy]}');
    }
    if (f[statusCompletedKey] == true) sb.write('&status[]=end');
    if (f[statusOngoingKey] == true) sb.write('&status[]=on-going');
    if (f[statusCanceledKey] == true) sb.write('&status[]=canceled');
    if (f[statusOnHoldKey] == true) sb.write('&status[]=on-hold');
    _genresMap.forEach((key, slug) {
      if (f[key] == true) sb.write('&genre[]=$slug');
    });
    if (_searchOperId != null) {
      // 0 = OR, 1 = AND (Madara's `op` parameter).
      sb.write('&op=${f[_searchOperId] == 1 ? '1' : '0'}');
    }
    return sb.toString();
  }

  @override
  Future<List<NovelInfo>> search(
    String query, {
    int? page,
    Map<int, Object?>? filters,
  }) async {
    if (!hasSearch) return const [];
    final p = page ?? startIndex;
    if (!isSearchIncrementing && p > startIndex) return const [];
    final f = {...defaultFilterValues(_filters), ...?filters};
    final url = createSearchString(query, p, f);
    return parseList(await http.getDocument(url), search: true);
  }

  /// Parses a page of novel cards.
  List<NovelInfo> parseList(Document doc, {required bool search}) {
    final sel = search ? config.searchNovelSel : config.latestNovelSel;
    final out = <NovelInfo>[];
    for (final v in doc.querySelectorAll(sel)) {
      final a = v.querySelector('a');
      if (a == null) continue;
      var title = attr(a, 'title');
      if (title.isEmpty) title = jsoupText(a);
      final img = a.querySelector('img');
      out.add(NovelInfo(
        link: shrinkUrl(attr(a, 'href'), UrlType.novel),
        title: title,
        imageUrl: img != null ? imgSrc(img) : '',
        language: language,
      ));
    }
    return out;
  }

  // ---------------------------------------------------------------- novel

  /// Picks the biggest image of an `<img>` (handles lazy-loading attrs).
  static String imgSrc(Element img) {
    final srcset = attr(img, 'data-srcset');
    if (srcset.isNotEmpty) {
      var maxSize = 0;
      var maxUrl = '';
      for (final m in RegExp(r'(http.*?) (\d+)w').allMatches(srcset)) {
        final size = int.parse(m.group(2)!);
        if (size > maxSize) {
          maxSize = size;
          maxUrl = m.group(1)!.trim();
        }
      }
      return maxUrl;
    }
    for (final a in ['data-src', 'data-lazy-src']) {
      final v = attr(img, a);
      if (v.isNotEmpty) return v;
    }
    return attr(img, 'src');
  }

  String parseNovelDescription(Document doc) {
    final summary = doc.querySelector('div.summary__content');
    if (summary != null) {
      return summary.querySelectorAll('p').map(jsoupText).join('\n');
    }
    final excerpt = doc.querySelector('div.manga-excerpt');
    return excerpt != null ? jsoupText(excerpt) : '';
  }

  static const _statusMap = {
    'OnGoing': NovelStatus.publishing,
    'Ongoing': NovelStatus.publishing,
    'Completed': NovelStatus.completed,
    'Canceled': NovelStatus.paused,
    'On Hold': NovelStatus.paused,
  };

  @override
  Future<NovelInfo> parseNovel(String novelUrl, {bool loadChapters = true}) async {
    var doc = await http.getDocument(expandUrl(novelUrl, UrlType.novel));
    final content = doc.querySelector('div.post-content');

    // Remove "HOT" / "NEW" badges from the title.
    final titleEl = doc.querySelector(config.novelPageTitleSel);
    titleEl?.querySelectorAll('span').forEach((e) => e.remove());

    // If there is a "Release" item it comes before "Status": take the last.
    final statusItems =
        doc.querySelector('div.post-status')?.querySelectorAll('div.post-content_item') ??
            const <Element>[];
    final statusText = statusItems.isEmpty
        ? ''
        : jsoupText(statusItems.last.querySelector('div.summary-content'));

    final imgEl =
        doc.querySelector('div.summary_image')?.querySelector('img.img-responsive');

    List<String> links(String sel) =>
        content?.querySelector(sel)?.querySelectorAll('a').map(jsoupText).toList() ??
            const [];

    final info = NovelInfo(
      link: novelUrl,
      title: jsoupText(titleEl),
      description: parseNovelDescription(doc),
      imageUrl: imgEl != null ? imgSrc(imgEl) : '',
      status: _statusMap[statusText] ?? NovelStatus.unknown,
      authors: links('div.author-content'),
      artists: links('div.artist-content'),
      genres: links('div.genres-content'),
      language: language,
    );

    if (loadChapters) {
      if (config.chaptersScriptLoaded) {
        if (config.ajaxUsesFormData) {
          final id = attr(doc.querySelector(config.ajaxFormDataSel),
              config.ajaxFormDataAttr);
          doc = await http.postDocument('$baseUrl${config.ajaxFormDataUrl}',
              form: {'action': 'manga_get_chapters', 'manga': id});
        } else {
          final slug = novelUrl.endsWith('/') ? novelUrl : '$novelUrl/';
          doc = await http.postDocument(
              '$baseUrl/${config.shrinkUrlNovel}/$slug${config.ajaxSeriesUrl}');
        }
      }
      info.chapters = parseChapters(doc);
    }
    return info;
  }

  List<NovelChapter> parseChapters(Document doc) {
    final list = doc.querySelectorAll(config.chaptersListSelector);
    final reversed = config.chaptersOrderReversed;
    var order = reversed ? list.length : -1;
    final chapters = <NovelChapter>[];
    for (final v in list) {
      order += reversed ? -1 : 1;
      final a = v.querySelector('a');
      if (a == null) continue;
      final link = shrinkUrl(attr(a, 'href'), UrlType.chapter);
      if (link == '#') continue;
      chapters.add(NovelChapter(
        title: jsoupText(a),
        link: link,
        release: jsoupText(v.querySelector('span.chapter-release-date')),
        order: order.toDouble(),
      ));
    }
    return reversed ? chapters.reversed.toList() : chapters;
  }

  // ---------------------------------------------------------------- chapter

  @override
  Future<String> getPassage(String chapterUrl) async {
    final doc = await http.getDocument(expandUrl(chapterUrl, UrlType.chapter));
    final post = doc.querySelector('div.c-blog-post') ?? doc.body!;
    final title = jsoupText(post.querySelector('ol.breadcrumb li.active'));
    final el = post.querySelector('div.text-left') ??
        post.querySelector('div.reading-content') ??
        post;

    // Chapter title before the text.
    if (title.isNotEmpty) {
      el.nodes.insert(0, Element.html('<h1>${htmlEscape(title)}</h1>'));
    }
    // Remove unwanted elements.
    el.querySelectorAll('div.lnbad-tag').forEach((e) => e.remove());
    el
        .querySelectorAll('i.icon.j_open_para_comment.j_para_comment_count')
        .forEach((e) => e.remove());

    return pageOfElem(el, removeStyleAttr: true, customStyle: config.customStyle);
  }

  // ---------------------------------------------------------------- urls

  @override
  String expandUrl(String url, UrlType type) {
    if (url.startsWith('http://') || url.startsWith('https://')) return url;
    return '$baseUrl/${config.shrinkUrlNovel}/$url';
  }

  @override
  String shrinkUrl(String url, UrlType type) => url.replaceAll(
      RegExp('https?://.*?/${RegExp.escape(config.shrinkUrlNovel)}/'), '');
}
