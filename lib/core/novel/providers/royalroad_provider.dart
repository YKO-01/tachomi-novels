import 'package:dio/dio.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;

/// Standalone RoyalRoad client. Dependencies: dio, html.
/// Source reference: https://github.com/miru-project/repo/blob/main/repo/royalroad.com.js
/// Fetches public HTML; does not include a reader widget.
class RoyalRoadProvider {
  RoyalRoadProvider({String baseUrl = 'https://www.royalroad.com', Dio? client})
    : _origin = Uri.parse(baseUrl),
      _dio =
          client ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 25),
              responseType: ResponseType.plain,
            ),
          );

  final Uri _origin;
  final Dio _dio;

  String _url(String? value) {
    if (value == null || value.trim().isEmpty) return '';
    final uri = _origin.resolve(value.trim());
    if (!uri.hasAuthority || !['http', 'https'].contains(uri.scheme)) {
      throw const FormatException('Expected an HTTP URL.');
    }
    return uri.toString();
  }

  Future<dom.Document> _get(String path, [Map<String, String>? params]) async {
    var uri = Uri.parse(_url(path));
    if (uri.origin != _origin.origin) {
      throw ArgumentError('Expected a RoyalRoad URL on ${_origin.origin}.');
    }
    if (params != null) uri = uri.replace(queryParameters: params);
    final response = await _dio.get<String>(uri.toString());
    final doc = html.parse(response.data ?? '');
    if (doc.querySelector('a[href*="/fictions/"]') == null) {
      throw const FormatException(
        'RoyalRoad page not recognized; request may be blocked or site layout changed.',
      );
    }
    return doc;
  }

  Future<RoyalRoadPage> latest({int page = 1}) =>
      _browse('/fictions/latest-updates', page, {});

  Future<RoyalRoadPage> search(String keyword, {int page = 1}) =>
      _browse('/fictions/search', page, {'title': keyword.trim()});

  Future<RoyalRoadPage> _browse(
    String path,
    int page,
    Map<String, String> params,
  ) async {
    if (page < 1) throw ArgumentError.value(page, 'page');
    final doc = await _get(path, {...params, 'page': '$page'});
    final novels = <RoyalRoadNovel>[];
    for (final item in doc.querySelectorAll('.fiction-list-item')) {
      final link = item.querySelector('.fiction-title a');
      final url = _url(link?.attributes['href']);
      if (link == null || url.isEmpty) continue;
      final image = item.querySelector('img');
      novels.add(
        RoyalRoadNovel(
          title: link.text.trim(),
          url: url,
          cover: _url(
            image?.attributes['data-src'] ?? image?.attributes['src'],
          ),
          tags: item
              .querySelectorAll('.fiction-tag')
              .map((e) => e.text.trim())
              .toList(),
        ),
      );
    }
    final hasNext = doc.querySelectorAll('.pagination a[href]').any((link) {
      if (link.parent?.classes.contains('disabled') == true) return false;
      final uri = Uri.tryParse(link.attributes['href'] ?? '');
      return (int.tryParse(uri?.queryParameters['page'] ?? '') ?? 0) > page;
    });
    return RoyalRoadPage(novels, page, hasNext);
  }

  /// Returns chapters in the order shown in RoyalRoad's table of contents.
  Future<RoyalRoadNovel> detail(String url) async {
    final doc = await _get(url);
    final title = doc.querySelector('h1')?.text.trim() ?? '';
    final description = doc.querySelector('.description .hidden-content');
    if (title.isEmpty || description == null) {
      throw const FormatException(
        'RoyalRoad novel detail layout not recognized.',
      );
    }
    final chapters = <RoyalRoadChapter>[];
    final seen = <String>{};
    for (final row in doc.querySelectorAll('#chapters .chapter-row')) {
      final link = row.querySelector('a[href]');
      final chapterUrl = _url(link?.attributes['href']);
      if (link == null || chapterUrl.isEmpty || !seen.add(chapterUrl)) continue;
      chapters.add(
        RoyalRoadChapter(
          link.text.trim(),
          chapterUrl,
          DateTime.tryParse(
            row.querySelector('time')?.attributes['datetime'] ?? '',
          ),
        ),
      );
    }
    final cover =
        doc.querySelector('img[data-type="cover"]') ??
        doc.querySelector('.cover-image-container img');
    return RoyalRoadNovel(
      title: title,
      url: _url(url),
      cover: _url(cover?.attributes['src']),
      description: _paragraphs(description).join('\n\n'),
      author:
          doc.querySelector('.fic-title a[href*="/profile/"]')?.text.trim() ??
          doc
              .querySelector('a[href*="/profile/"][rel="author"]')
              ?.text
              .trim() ??
          '',
      tags: doc
          .querySelectorAll('.fiction-info .fiction-tag')
          .map((e) => e.text.trim())
          .toList(),
      chapters: chapters,
    );
  }

  Future<List<RoyalRoadChapter>> chapters(String novelUrl) async =>
      (await detail(novelUrl)).chapters;

  Future<RoyalRoadChapterContent> read(String chapterUrl) async {
    final doc = await _get(chapterUrl);
    final body = doc.querySelector('.chapter-content');
    final title = doc.querySelector('h1')?.text.trim() ?? '';
    if (body == null || title.isEmpty) {
      throw const FormatException(
        'Chapter text unavailable or layout changed.',
      );
    }
    // RoyalRoad can include non-visible spans; omit simple CSS-hidden classes.
    for (final style in doc.querySelectorAll('style')) {
      for (final rule in RegExp(
        r'\.([a-zA-Z_][\w-]*)\s*\{[^}]*display\s*:\s*none\b[^}]*\}',
        caseSensitive: false,
      ).allMatches(style.text)) {
        for (final node in body.querySelectorAll('.${rule.group(1)}')) {
          node.remove();
        }
      }
    }
    String? previous;
    String? next;
    for (final link in doc.querySelectorAll('a[href*="/chapter/"]')) {
      final label = link.text
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim()
          .toLowerCase();
      if (label == 'previous chapter') previous = _url(link.attributes['href']);
      if (label == 'next chapter') next = _url(link.attributes['href']);
    }
    return RoyalRoadChapterContent(
      title,
      _url(chapterUrl),
      _paragraphs(body),
      previousUrl: previous,
      nextUrl: next,
    );
  }

  void close() => _dio.close(force: true);
}

List<String> _paragraphs(dom.Element element) {
  final root = element.clone(true);
  for (final node in root.querySelectorAll(
    'script, style, [hidden], .hidden, .d-none',
  )) {
    node.remove();
  }
  for (final node in root.querySelectorAll('[style]')) {
    if (RegExp(
      r'(?:display\s*:\s*none|visibility\s*:\s*hidden)',
      caseSensitive: false,
    ).hasMatch(node.attributes['style'] ?? '')) {
      node.remove();
    }
  }
  for (final node in root.querySelectorAll('br, hr')) {
    node.replaceWith(dom.Text('\n'));
  }
  for (final node in root.querySelectorAll('td, th')) {
    node.nodes.add(dom.Text('\t'));
  }
  for (final node in root.querySelectorAll(
    'p, div, h1, h2, h3, h4, li, blockquote, tr',
  )) {
    node.nodes.add(dom.Text('\n'));
  }
  return root.text
      .replaceAll('\u00a0', ' ')
      .split(RegExp(r'[\r\n]+'))
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .toList();
}

class RoyalRoadPage {
  const RoyalRoadPage(this.items, this.page, this.hasNextPage);
  final List<RoyalRoadNovel> items;
  final int page;
  final bool hasNextPage;
}

class RoyalRoadNovel {
  const RoyalRoadNovel({
    required this.title,
    required this.url,
    required this.cover,
    this.description = '',
    this.author = '',
    this.tags = const [],
    this.chapters = const [],
  });
  final String title;
  final String url;
  final String cover;
  final String description;
  final String author;
  final List<String> tags;
  final List<RoyalRoadChapter> chapters;
  String get id => RegExp(r'/fiction/(\d+)').firstMatch(url)?.group(1) ?? '';
}

class RoyalRoadChapter {
  const RoyalRoadChapter(this.title, this.url, this.publishedAt);
  final String title;
  final String url;
  final DateTime? publishedAt;
}

class RoyalRoadChapterContent {
  const RoyalRoadChapterContent(
    this.title,
    this.url,
    this.paragraphs, {
    this.previousUrl,
    this.nextUrl,
  });
  final String title;
  final String url;
  final List<String> paragraphs;
  final String? previousUrl;
  final String? nextUrl;
  String get text => paragraphs.join('\n\n');
}
