import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/models/manga.dart';
import '../../../core/models/manga_chapter.dart';
import '../../../core/services/manga_service.dart';
import '../../../core/manga/providers/like_manga_ar_provider.dart';
import '../../../core/services/library_service.dart';
import '../../../core/services/provider_access_service.dart';
import '../../../core/services/favorites_service.dart';
import '../../../shared/constants/app_constants.dart';

// Browse state for the manga grid (filter / search / sort)
final mangaBrowseNotifierProvider =
    StateNotifierProvider<MangaBrowseNotifier, AsyncValue<List<Manga>>>((ref) {
      final mangaService = ref.watch(mangaServiceProvider);
      final notifier =
          MangaBrowseNotifier(
              mangaService,
              sourcesEnabled: () =>
                  ref.read(additionalProvidersEnabledProvider),
            )
            ..sourceId = mangaSourceFor(
              ref.read(additionalProvidersEnabledProvider),
            );
      // The config JSON picks the catalog: "success" -> Like Manga Arabic,
      // anything else (failure, invalid, offline) -> Default catalog.
      ref.listen<AsyncValue<bool>>(providerAccessProvider, (previous, next) {
        if (next.isLoading) return;
        final id = mangaSourceFor(next.valueOrNull ?? false);
        if (notifier.sourceId != id || (previous?.isLoading ?? true)) {
          // Defer so additionalProvidersEnabledProvider has caught up with
          // the new access value before the source switch checks it.
          Future.microtask(() {
            if (notifier.mounted) notifier.selectSource(id);
          });
        }
      });
      return notifier;
    });

String mangaSourceFor(bool enabled) =>
    enabled ? LikeMangaArabicProvider.sourceId : 'legacy';

class MangaBrowseNotifier extends StateNotifier<AsyncValue<List<Manga>>> {
  final MangaService _mangaService;
  List<Manga> _allMangas = [];
  String sourceId = 'legacy';
  int _request = 0;
  int _offset = 0;
  bool hasMore = true;
  bool loadingMore = false;
  bool _searching = false;
  String? _sortBy;
  String _currentFilter = AppConstants.filterAll;

  MangaBrowseNotifier(this._mangaService, {bool Function()? sourcesEnabled})
    : _sourcesEnabled = sourcesEnabled ?? (() => true),
      super(const AsyncValue.loading());
  final bool Function() _sourcesEnabled;

  Future<void> loadMangas() async {
    final request = ++_request;
    _searching = false;
    _offset = 0;
    loadingMore = false;
    hasMore = true;
    state = const AsyncValue.loading();
    try {
      final mangas = await _mangaService.getSourceMangas(
        sourceId,
        category: _siteCategory,
      );
      if (!mounted || request != _request) return;
      _offset = sourceId == 'LIKEMANGA' ? 36 : 10;
      hasMore = sourceId != 'legacy' && mangas.isNotEmpty;
      _allMangas = mangas;
      _applyCurrentFilter();
    } catch (e, stackTrace) {
      if (mounted && request == _request) {
        state = AsyncValue.error(e, stackTrace);
      }
    }
  }

  /// Like Manga Arabic lists have no genres: its categories are loaded
  /// from the site's genre pages instead of being filtered here.
  bool get _filtersOnSite => _mangaService.filtersOnSite(sourceId);
  String get _siteCategory =>
      _filtersOnSite ? _currentFilter : AppConstants.filterAll;

  void filterMangas(String filter) {
    if (filter == _currentFilter) return;
    _currentFilter = filter;
    if (_filtersOnSite) {
      loadMangas();
    } else {
      _applyCurrentFilter();
    }
  }

  void _applyCurrentFilter() {
    List<Manga> filteredMangas;
    if (_currentFilter == AppConstants.filterAll || _filtersOnSite) {
      filteredMangas = _allMangas;
    } else {
      filteredMangas = _allMangas
          .where(
            (manga) => manga.genres.any(
              (genre) => genre.toLowerCase() == _currentFilter.toLowerCase(),
            ),
          )
          .toList();
    }

    state = AsyncValue.data(filteredMangas);
    if (_sortBy != null) sortMangas(_sortBy!);
  }

  void sortMangas(String sortBy) {
    _sortBy = sortBy;
    state.whenData((mangas) {
      final sortedMangas = List<Manga>.from(mangas);

      switch (sortBy) {
        case AppConstants.sortPopular:
        case AppConstants.sortRating:
        case AppConstants.sortViews:
          sortedMangas.sort((a, b) => b.rating.compareTo(a.rating));
          break;
        case AppConstants.sortLatest:
          sortedMangas.sort((a, b) => a.title.compareTo(b.title));
          break;
      }

      state = AsyncValue.data(sortedMangas);
    });
  }

  Future<void> selectSource(String id) async {
    sourceId = id == 'legacy' || _sourcesEnabled() ? id : 'legacy';
    await loadMangas();
  }

  Future<void> loadMore() async {
    if (loadingMore || !hasMore || _searching) return;
    loadingMore = true;
    final request = _request;
    try {
      final mangas = await _mangaService.getSourceMangas(
        sourceId,
        offset: _offset,
        category: _siteCategory,
      );
      if (!mounted || request != _request) return;
      _offset += sourceId == 'LIKEMANGA' ? 36 : 10;
      final ids = _allMangas.map((m) => m.id).toSet();
      final additions = mangas.where((m) => ids.add(m.id)).toList();
      hasMore = additions.isNotEmpty;
      _allMangas = [..._allMangas, ...additions];
      _applyCurrentFilter();
    } finally {
      if (request == _request) loadingMore = false;
    }
  }

  Future<void> searchMangas(String query) async {
    if (query.trim().isEmpty) {
      await loadMangas();
      return;
    }
    final request = ++_request;
    _searching = true;
    hasMore = false;
    state = const AsyncValue.loading();
    try {
      final mangas = await _mangaService.searchSourceMangas(sourceId, query);
      if (!mounted || request != _request) return;
      _allMangas = mangas;
      _applyCurrentFilter();
    } catch (e, stack) {
      if (mounted && request == _request) state = AsyncValue.error(e, stack);
    }
  }
}

// Manga details + chapters
final mangaDetailsProvider = FutureProvider.family<Manga?, String>((
  ref,
  mangaId,
) async {
  final mangaService = ref.watch(mangaServiceProvider);
  return await mangaService.getMangaById(mangaId);
});

final mangaChaptersProvider = FutureProvider.family<List<MangaChapter>, String>(
  (ref, mangaId) async {
    final mangaService = ref.watch(mangaServiceProvider);
    return await mangaService.getChaptersByMangaId(mangaId);
  },
);

// Mangas saved in the library (shares the same id storage as novels)
final mangaLibraryProvider = FutureProvider<List<Manga>>((ref) async {
  ref.watch(additionalProvidersEnabledProvider);
  final mangaService = ref.watch(mangaServiceProvider);
  final libraryIds = await LibraryService.getLibraryNovelIds();
  if (libraryIds.isEmpty) return [];

  return mangaService.getSavedMangas(libraryIds);
});

// Favorite mangas (shares the same id storage as novels)
final mangaFavoritesProvider = FutureProvider<List<Manga>>((ref) async {
  ref.watch(additionalProvidersEnabledProvider);
  final mangaService = ref.watch(mangaServiceProvider);
  final favoriteIds = await FavoritesService.getFavoriteNovelIds();
  if (favoriteIds.isEmpty) return [];

  return mangaService.getSavedMangas(favoriteIds);
});

final mangaChapterProvider =
    FutureProvider.family<MangaChapter?, (String, String)>((ref, ids) {
      return ref.watch(mangaServiceProvider).getChapterById(ids.$1, ids.$2);
    });
