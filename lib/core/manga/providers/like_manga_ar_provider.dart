import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

import '../domain/manga_details.dart';
import '../domain/manga_source.dart';
import '../domain/manga_summary.dart';
import 'manga_provider.dart';

typedef ArabicHtmlFetcher = Future<String> Function(Uri uri);

class LikeMangaArabicProvider implements MangaProvider, GenreMangaProvider {
  LikeMangaArabicProvider({ArabicHtmlFetcher? fetcher})
    : _fetcher = fetcher ?? _fetchHtml;

  static const sourceId = 'LIKEMANGANET';
  static const _origin = 'https://like-manga.net';
  static const _pageSize = 10;
  static const _blockedGenres = {
    'adult',
    'hentai',
    'ecchi',
    'smut',
    'للبالغين',
    'إباحي',
    'اباحي',
  };

  final ArabicHtmlFetcher _fetcher;

  @override
  MangaSource get source => const MangaSource(
    id: sourceId,
    name: 'Like Manga العربية',
    locale: 'ar',
    contentType: 'MANGA',
  );

  /// Genre slugs on like-manga.net (decoded). The site has several
  /// spellings per genre; these are the biggest ones (checked 2026-12-10).
  @override
  Map<String, String> get categoryGenres => const {
    'Action': 'اكشن',
    'Fantasy': 'فنتازيا',
    'Martial Arts': 'فنون-قتاليه',
    'Murim': 'موريم',
    'Drama': 'دراما',
    'Shounen': 'شونين',
  };

  @override
  Future<List<MangaSummary>> getMangaList({required int offset}) =>
      _listing(['manga', ''], offset);

  @override
  Future<List<MangaSummary>> getGenreMangaList({
    required String category,
    required int offset,
  }) {
    final genre = categoryGenres[category];
    if (genre == null) throw ArgumentError.value(category, 'category');
    return _listing(['manga-genre', genre, ''], offset);
  }

  /// A listing page (all titles or one genre), newest updates first.
  Future<List<MangaSummary>> _listing(List<String> path, int offset) async {
    final page = offset ~/ _pageSize + 1;
    final uri = Uri.parse(_origin).replace(
      pathSegments: path,
      queryParameters: {'page': '$page', 'order': 'update'},
    );
    final document = html_parser.parse(await _fetcher(uri));
    return document
        .querySelectorAll('.page-item-detail.manga')
        .map((item) {
          final link = item.querySelector('.post-title a');
          final image = item.querySelector('.item-thumb img');
          final url = link?.attributes['href'] ?? '';
          if (url.isEmpty) return null;
          return MangaSummary(
            id: url,
            sourceId: sourceId,
            sourceName: source.name,
            title: link!.text.trim(),
            coverUrl: _bestImageUrl(image),
            url: url,
            publicUrl: url,
            rating:
                (double.tryParse(
                      item.querySelector('.score')?.text.trim() ?? '',
                    ) ??
                    0) /
                5,
            tags: const [],
          );
        })
        .whereType<MangaSummary>()
        .toList(growable: false);
  }

  @override
  Future<List<MangaSummary>> searchManga({required String query}) async {
    final uri = Uri.parse(
      '$_origin/',
    ).replace(queryParameters: {'s': query.trim(), 'post_type': 'wp-manga'});
    final document = html_parser.parse(await _fetcher(uri));
    return document
        .querySelectorAll('.c-tabs-item__content')
        .map((item) {
          final link = item.querySelector('.post-title a');
          final image = item.querySelector('.tab-thumb img');
          final url = link?.attributes['href'] ?? '';
          if (url.isEmpty) return null;
          return MangaSummary(
            id: url,
            sourceId: sourceId,
            sourceName: source.name,
            title: link!.text.trim(),
            coverUrl:
                image?.attributes['data-src'] ?? image?.attributes['src'] ?? '',
            url: url,
            publicUrl: url,
            rating: 0,
            tags: const [],
          );
        })
        .whereType<MangaSummary>()
        .toList(growable: false);
  }

  @override
  Future<MangaDetails> getMangaDetails({
    required String mangaId,
    MangaSummary? summary,
  }) async {
    final url = summary?.url ?? mangaId;
    final document = html_parser.parse(await _fetcher(Uri.parse(url)));
    final genres = document
        .querySelectorAll('.genres-content a')
        .map((item) => item.text.trim())
        .where((item) => item.isNotEmpty)
        .toList(growable: false);
    if (genres.any((genre) => _blockedGenres.contains(genre.toLowerCase()))) {
      throw StateError('This title is hidden by the adult-content filter');
    }
    final author = document.querySelector('.author-content')?.text.trim() ?? '';
    final title = document
        .querySelector('.profile-manga .post-title h1')
        ?.text
        .trim();
    final cover = document.querySelector('.summary_image img');
    final rating = double.tryParse(
      document.querySelector('#averagerate')?.text.trim() ?? '',
    );
    final chapters = document
        .querySelectorAll('.wp-manga-chapter a')
        .map((link) {
          final label = link.text.trim();
          final number = RegExp(
            r'([0-9]+(?:\.[0-9]+)?)',
          ).firstMatch(label)?.group(1);
          return MangaChapter(
            id: link.attributes['href'] ?? '',
            title: label,
            number: double.tryParse(number ?? '') ?? 0,
            volume: 0,
            scanlator: '',
          );
        })
        .where((chapter) => chapter.id.isNotEmpty)
        .toList(growable: false);
    final detailsSummary = MangaSummary(
      id: mangaId,
      sourceId: sourceId,
      sourceName: source.name,
      title: title?.isNotEmpty == true ? title! : (summary?.title ?? ''),
      coverUrl: _bestImageUrl(cover, fallback: summary?.coverUrl ?? ''),
      url: url,
      publicUrl: url,
      rating: rating == null ? (summary?.rating ?? 0) : rating / 5,
      tags: genres,
    );
    return MangaDetails(
      summary: detailsSummary,
      description:
          document
              .querySelector('.description-summary .summary__content')
              ?.text
              .trim() ??
          '',
      authors: author.isEmpty || author.toLowerCase() == 'updating'
          ? const []
          : [author],
      chapters: chapters,
    );
  }

  @override
  Future<ChapterPages> getChapterPages({required String chapterId}) async {
    final document = html_parser.parse(await _fetcher(Uri.parse(chapterId)));
    final pages = document
        .querySelectorAll('.reading-content .page-break img, .page-break img')
        .map(
          (image) =>
              image.attributes['data-src'] ?? image.attributes['src'] ?? '',
        )
        .where((url) => url.startsWith('http'))
        .toSet()
        .toList(growable: false);
    if (pages.isEmpty) throw StateError('No readable chapter pages were found');
    return ChapterPages(
      urls: pages,
      headers: const {
        'Referer': '$_origin/',
        'User-Agent':
            'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 Mobile/15E148 Futon/9.6.14',
      },
    );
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
          'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 Mobile/15E148 Futon/9.6.14',
        )
        ..set(HttpHeaders.refererHeader, '$_origin/');
      final response = await request.close().timeout(
        const Duration(seconds: 60),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException(
          'Like Manga العربية returned HTTP ${response.statusCode}',
          uri: uri,
        );
      }
      return await response.transform(const Utf8Decoder()).join();
    } finally {
      client.close();
    }
  }

  static String _bestImageUrl(Element? image, {String fallback = ''}) {
    if (image == null) return fallback;
    final srcset = image.attributes['srcset'];
    if (srcset != null && srcset.trim().isNotEmpty) {
      final candidates = srcset.split(',').map((candidate) {
        final parts = candidate.trim().split(RegExp(r'\s+'));
        final width = parts.length > 1
            ? int.tryParse(parts.last.replaceAll('w', '')) ?? 0
            : 0;
        return (url: parts.first, width: width);
      }).toList()..sort((a, b) => b.width.compareTo(a.width));
      if (candidates.isNotEmpty) return candidates.first.url;
    }
    return image.attributes['data-src'] ?? image.attributes['src'] ?? fallback;
  }
}
