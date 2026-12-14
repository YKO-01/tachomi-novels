import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

import '../domain/manga_details.dart';
import '../domain/manga_source.dart';
import '../domain/manga_summary.dart';
import 'manga_provider.dart';

typedef HtmlFetcher = Future<String> Function(Uri uri);

class LikeMangaProvider implements MangaProvider {
  LikeMangaProvider({HtmlFetcher? fetcher}) : _fetcher = fetcher ?? _fetchHtml;

  static const sourceId = 'LIKEMANGA';
  static const _origin = 'https://likemanga.ink';
  static const _pageSize = 36;
  static const _blockedGenres = {'adult', 'hentai', 'ecchi', 'smut'};

  final HtmlFetcher _fetcher;

  @override
  MangaSource get source => const MangaSource(
    id: sourceId,
    name: 'LikeManga',
    locale: 'en',
    contentType: 'MANGA',
  );

  @override
  Future<List<MangaSummary>> getMangaList({required int offset}) async {
    final page = offset == 0 ? 1 : (offset / _pageSize).ceil() + 1;
    final uri = Uri.parse('$_origin/search/lastest-manga/').replace(
      queryParameters: {
        'act': 'search',
        'f[status]': 'all',
        'f[sortby]': 'lastest-manga',
        'pageNum': '$page',
      },
      fragment: 'pages',
    );
    final document = html_parser.parse(await _fetcher(uri));
    return document
        .querySelectorAll('.video.position-relative')
        .map((card) {
          final link =
              card.querySelector('.title-manga a') ?? card.querySelector('a');
          final image = card.querySelector('img');
          if (link == null) return null;
          final path = link.attributes['href'] ?? '';
          final tooltipSelector = image?.attributes['data-jtip'];
          final tooltip = tooltipSelector == null
              ? null
              : document.querySelector(tooltipSelector);
          final tags = _tooltipGenres(tooltip);
          if (tags.any((tag) => _blockedGenres.contains(tag.toLowerCase()))) {
            return null;
          }
          return MangaSummary(
            id: path,
            sourceId: sourceId,
            sourceName: source.name,
            title: link.text.trim(),
            coverUrl: _absolute(image?.attributes['src'] ?? ''),
            url: path,
            publicUrl: _absolute(path),
            rating: 0,
            tags: tags,
          );
        })
        .whereType<MangaSummary>()
        .toList(growable: false);
  }

  @override
  Future<List<MangaSummary>> searchManga({required String query}) async {
    final uri = Uri.parse(
      '$_origin/search/',
    ).replace(queryParameters: {'q': query.trim()});
    final document = html_parser.parse(await _fetcher(uri));
    final links = document.querySelectorAll(
      '.video.position-relative .title-manga a, .search-story-item a',
    );
    return links
        .map((link) {
          final path = link.attributes['href'] ?? '';
          if (path.isEmpty || path.contains('/chapter-')) return null;
          final image = _ancestorWithClass(link, 'video')?.querySelector('img');
          return MangaSummary(
            id: path,
            sourceId: sourceId,
            sourceName: source.name,
            title: link.text.trim().isEmpty
                ? (image?.attributes['alt'] ?? '')
                : link.text.trim(),
            coverUrl: _absolute(image?.attributes['src'] ?? ''),
            url: path,
            publicUrl: _absolute(path),
            rating: 0,
            tags: const [],
          );
        })
        .whereType<MangaSummary>()
        .toSet()
        .toList(growable: false);
  }

  @override
  Future<MangaDetails> getMangaDetails({
    required String mangaId,
    MangaSummary? summary,
  }) async {
    final document = html_parser.parse(
      await _fetcher(Uri.parse(_absolute(summary?.url ?? mangaId))),
    );
    final genres = document
        .querySelectorAll('.kind a')
        .map((item) => item.text.trim())
        .where((item) => item.isNotEmpty)
        .toList(growable: false);
    if (genres.any((tag) => _blockedGenres.contains(tag.toLowerCase()))) {
      throw StateError('This title is hidden by the adult-content filter');
    }
    final title = document.querySelector('#title-detail-manga')?.text.trim();
    final cover = document.querySelector('.detail-info .col-image img');
    final author = document.querySelector('.author p.col-8')?.text.trim() ?? '';
    final rawRating = document
        .querySelector('#rating_value')
        ?.attributes['value'];
    final detailsSummary = MangaSummary(
      id: mangaId,
      sourceId: sourceId,
      sourceName: source.name,
      title: title?.isNotEmpty == true ? title! : (summary?.title ?? ''),
      coverUrl: _absolute(cover?.attributes['src'] ?? summary?.coverUrl ?? ''),
      url: summary?.url ?? mangaId,
      publicUrl: _absolute(summary?.url ?? mangaId),
      rating: (double.tryParse(rawRating ?? '') ?? 0) / 5,
      tags: genres,
    );
    final chapters = document
        .querySelectorAll('.list-chapter .wp-manga-chapter a')
        .map((link) {
          final path = link.attributes['href'] ?? '';
          final number = RegExp(
            r'chapter[- ]([0-9]+(?:\.[0-9]+)?)',
            caseSensitive: false,
          ).firstMatch('$path ${link.text}')?.group(1);
          return MangaChapter(
            id: path,
            title: link.text.trim(),
            number: double.tryParse(number ?? '') ?? 0,
            volume: 0,
            scanlator: '',
          );
        })
        .toList(growable: false);
    return MangaDetails(
      summary: detailsSummary,
      description:
          document.querySelector('#summary_shortened')?.text.trim() ?? '',
      authors: author.isEmpty || author.toLowerCase() == 'updating'
          ? const []
          : [author],
      chapters: chapters,
    );
  }

  @override
  Future<ChapterPages> getChapterPages({required String chapterId}) async {
    final document = html_parser.parse(
      await _fetcher(Uri.parse(_absolute(chapterId))),
    );
    final pages = document
        .querySelectorAll('.page-chapter img')
        .map(
          (image) =>
              image.attributes['data-src'] ?? image.attributes['src'] ?? '',
        )
        .where((url) => url.startsWith('http'))
        .toList(growable: false);
    if (pages.isEmpty) throw StateError('No readable chapter pages were found');
    return ChapterPages(urls: pages, headers: const {'Referer': '$_origin/'});
  }

  static List<String> _tooltipGenres(Element? tooltip) {
    if (tooltip == null) return const [];
    for (final paragraph in tooltip.querySelectorAll('.message_main p')) {
      if (paragraph.querySelector('label')?.text.trim() != 'Genres:') continue;
      final text = paragraph.text.replaceFirst('Genres:', '');
      return text
          .split(',')
          .map((item) => item.trim())
          .where((item) => item.isNotEmpty)
          .toList(growable: false);
    }
    return const [];
  }

  static Element? _ancestorWithClass(Element element, String className) {
    Element? current = element;
    while (current != null) {
      if (current.classes.contains(className)) return current;
      current = current.parent;
    }
    return null;
  }

  static String _absolute(String value) {
    if (value.isEmpty || value.startsWith('http')) return value;
    return Uri.parse(_origin).resolve(value).toString();
  }

  static Future<String> _fetchHtml(Uri uri) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final request = await client.getUrl(uri);
      request.headers
        ..set(HttpHeaders.acceptHeader, 'text/html,application/xhtml+xml')
        ..set(
          HttpHeaders.userAgentHeader,
          'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) '
          'AppleWebKit/605.1.15 Mobile/15E148 Futon/9.6.14',
        );
      final response = await request.close().timeout(
        const Duration(seconds: 60),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException(
          'LikeManga returned HTTP ${response.statusCode}',
          uri: uri,
        );
      }
      return await response.transform(const Utf8Decoder()).join();
    } finally {
      client.close();
    }
  }
}
