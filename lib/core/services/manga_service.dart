import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/foundation.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/manga.dart';
import 'provider_access_service.dart';
import '../manga/providers/manga_provider.dart';
import '../manga/providers/like_manga_provider.dart';
import '../manga/providers/like_manga_ar_provider.dart';
import '../manga/domain/manga_details.dart' as remote;
import '../manga/domain/manga_summary.dart';
import '../models/manga_chapter.dart';

class MangaService {
  MangaService({
    List<MangaProvider>? providers,
    bool Function()? sourcesEnabled,
  }) : _providers =
           providers ?? [LikeMangaProvider(), LikeMangaArabicProvider()],
       _sourcesEnabled = sourcesEnabled ?? (() => true);
  final List<MangaProvider> _providers;
  final bool Function() _sourcesEnabled;
  List<MangaProvider> get providers =>
      _sourcesEnabled() ? _providers : const [];

  void _requireProviderAccess() {
    if (!_sourcesEnabled()) {
      throw StateError('This source is currently unavailable');
    }
  }

  final Map<String, Manga> _remoteMangas = {};
  final Map<String, Future<remote.MangaDetails>> _details = {};

  String _id(String source, String url) =>
      'manga-$source-${base64Url.encode(utf8.encode(url)).replaceAll('=', '')}';

  (MangaProvider, String)? _resolve(String id) {
    for (final provider in _providers) {
      final prefix = 'manga-${provider.source.id}-';
      if (id.startsWith(prefix)) {
        return (
          provider,
          utf8.decode(
            base64Url.decode(base64Url.normalize(id.substring(prefix.length))),
          ),
        );
      }
    }
    return null;
  }

  /// Whether [id] (manga or chapter) comes from a remote provider rather
  /// than the Drive JSON catalog.
  bool isRemote(String id) => _resolve(id) != null;

  Manga _convert(MangaSummary summary, {String description = ''}) {
    final manga = Manga(
      id: _id(summary.sourceId, summary.url),
      title: summary.title,
      coverImage: summary.coverUrl,
      description: description,
      genres: summary.tags,
      rating: summary.rating * 5,
      status: 'Ongoing',
      type: 'Manga',
      url: summary.publicUrl,
    );
    _remoteMangas[manga.id] = manga;
    return manga;
  }

  Future<remote.MangaDetails> _getDetails(String id) async {
    _requireProviderAccess();
    final resolved = _resolve(id)!;
    final pending = _details.putIfAbsent(
      id,
      () => resolved.$1.getMangaDetails(mangaId: resolved.$2),
    );
    try {
      return await pending;
    } catch (_) {
      _details.remove(id);
      rethrow;
    }
  }

  /// Whether [sourceId] filters the browse categories on the site (its
  /// listing has no genres to filter locally).
  bool filtersOnSite(String sourceId) => _providers.any(
    (p) => p.source.id == sourceId && p is GenreMangaProvider,
  );

  Future<List<Manga>> getSourceMangas(
    String sourceId, {
    int offset = 0,
    String category = 'All',
  }) async {
    if (sourceId == 'legacy') return getMangas();
    _requireProviderAccess();
    final provider = providers.firstWhere((p) => p.source.id == sourceId);
    final genres = provider is GenreMangaProvider
        ? provider as GenreMangaProvider
        : null;
    final summaries = genres?.categoryGenres.containsKey(category) ?? false
        ? await genres!.getGenreMangaList(category: category, offset: offset)
        : await provider.getMangaList(offset: offset);
    return summaries.map((s) => _convert(s)).toList();
  }

  Future<List<Manga>> searchSourceMangas(String sourceId, String query) async {
    if (sourceId == 'legacy') return searchMangas(query);
    _requireProviderAccess();
    final provider = providers.firstWhere((p) => p.source.id == sourceId);
    return (await provider.searchManga(
      query: query,
    )).map((s) => _convert(s)).toList();
  }

  Future<List<Manga>> getSavedMangas(List<String> ids) async {
    final result = <Manga>[];
    for (final id in ids) {
      if (id.startsWith('royalroad-')) continue;
      if (!_sourcesEnabled() && _resolve(id) != null) continue;
      final cached = _remoteMangas[id];
      if (cached != null) {
        result.add(cached);
        continue;
      }
      final manga = await getMangaById(id);
      if (manga != null) result.add(manga);
    }
    return result;
  }

  // Google Drive direct-download URLs for remote JSON files.
  // Share links (drive.google.com/file/d/<ID>/view) are converted to the
  // direct-download form: drive.google.com/uc?export=download&id=<ID>
  // https://drive.google.com/file/d/1kVUdBNT_NgjBnwR5E5ePubWMzEd4DyWq/view?usp=sharing
  // https://drive.google.com/file/d/1FgQARDB69i96Zlw_EE69tZNRL34lmMU9/view?usp=sharing
  static const String _mangasJsonUrl =
      'https://drive.google.com/uc?export=download&id=1kVUdBNT_NgjBnwR5E5ePubWMzEd4DyWq';
  static const String _chaptersJsonUrl =
      'https://drive.google.com/uc?export=download&id=1FgQARDB69i96Zlw_EE69tZNRL34lmMU9';

  // In-memory cache: both JSON files are large, fetch them once per session.
  static List<Manga>? _cachedMangas;
  static List<MangaChapter>? _cachedChapters;

  Future<List<Manga>> getMangas({bool forceRefresh = false}) async {
    if (_cachedMangas != null && !forceRefresh) {
      return List.from(_cachedMangas!);
    }

    debugPrint('MangaService: Fetching mangas from remote JSON...');
    final response = await http.get(Uri.parse(_mangasJsonUrl));
    if (response.statusCode != 200) {
      throw Exception('Failed to load mangas: ${response.statusCode}');
    }

    final Map<String, dynamic> jsonMap = json.decode(response.body);
    final List<dynamic> jsonList = jsonMap['mangas'] ?? [];
    _cachedMangas = jsonList.map((json) => Manga.fromJson(json)).toList();

    debugPrint(
      'MangaService: Loaded ${_cachedMangas!.length} mangas from JSON',
    );
    return List.from(_cachedMangas!);
  }

  Future<Manga?> getMangaById(String id) async {
    if (_resolve(id) != null) {
      final details = await _getDetails(id);
      return _convert(details.summary, description: details.description);
    }
    try {
      final mangas = await getMangas();
      return mangas.firstWhere((manga) => manga.id == id);
    } catch (e) {
      debugPrint('MangaService: Manga not found - $id');
      return null;
    }
  }

  Future<List<MangaChapter>> _getAllChapters({
    bool forceRefresh = false,
  }) async {
    if (_cachedChapters != null && !forceRefresh) {
      return _cachedChapters!;
    }

    debugPrint('MangaService: Fetching chapters from remote JSON...');
    final response = await http.get(Uri.parse(_chaptersJsonUrl));
    if (response.statusCode != 200) {
      throw Exception('Failed to load manga chapters: ${response.statusCode}');
    }

    final List<dynamic> jsonList = json.decode(response.body);
    _cachedChapters = jsonList
        .map((json) => MangaChapter.fromJson(json))
        .toList();

    debugPrint(
      'MangaService: Loaded ${_cachedChapters!.length} manga chapters from JSON',
    );
    return _cachedChapters!;
  }

  Future<List<MangaChapter>> getChaptersByMangaId(String mangaId) async {
    if (_resolve(mangaId) != null) {
      final details = await _getDetails(mangaId);
      final source = _resolve(mangaId)!.$1.source.id;
      return details.chapters
          .map(
            (c) => MangaChapter(
              id: _id(source, c.id),
              mangaId: mangaId,
              number: c.number,
              title: c.title,
              releaseDate: '',
              pages: const [],
              url: c.id,
            ),
          )
          .toList()
        ..sort((a, b) => a.number.compareTo(b.number));
    }
    try {
      final allChapters = await _getAllChapters();
      final chapters = allChapters
          .where((chapter) => chapter.mangaId == mangaId)
          .toList();
      chapters.sort((a, b) => a.number.compareTo(b.number));
      return chapters;
    } catch (e) {
      debugPrint('MangaService: Error loading chapters for $mangaId - $e');
      rethrow;
    }
  }

  Future<MangaChapter?> getChapterById(String mangaId, String chapterId) async {
    try {
      final chapters = await getChaptersByMangaId(mangaId);
      final chapter = chapters.firstWhere((chapter) => chapter.id == chapterId);
      final resolved = _resolve(chapterId);
      if (resolved == null) return chapter;
      final pages = await resolved.$1.getChapterPages(chapterId: resolved.$2);
      return MangaChapter(
        id: chapter.id,
        mangaId: mangaId,
        number: chapter.number,
        title: chapter.title,
        releaseDate: chapter.releaseDate,
        pages: pages.urls,
        url: chapter.url,
        headers: pages.headers,
      );
    } catch (e) {
      rethrow;
    }
  }

  Future<List<Manga>> searchMangas(String query) async {
    final mangas = await getMangas();
    final lowerQuery = query.toLowerCase();
    return mangas.where((manga) {
      return manga.title.toLowerCase().contains(lowerQuery) ||
          manga.genres.any((genre) => genre.toLowerCase().contains(lowerQuery));
    }).toList();
  }
}

final mangaServiceProvider = Provider<MangaService>((ref) {
  return MangaService(
    sourcesEnabled: () => ref.read(additionalProvidersEnabledProvider),
  );
});
