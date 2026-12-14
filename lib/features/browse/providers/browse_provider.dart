import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/novel/novel_sources.dart';
import '../../../core/models/novel.dart';
import '../../../core/services/novel_service.dart';
import '../../../core/services/library_service.dart';
import '../../../core/services/provider_access_service.dart';
import '../../../core/services/favorites_service.dart';
import '../../../shared/constants/app_constants.dart';

final browseProvider = FutureProvider<List<Novel>>((ref) async {
  final novelService = ref.watch(novelServiceProvider);
  return await novelService.getNovels();
});

final browseNotifierProvider =
    StateNotifierProvider<BrowseNotifier, AsyncValue<List<Novel>>>((ref) {
      final novelService = ref.watch(novelServiceProvider);
      final notifier =
          BrowseNotifier(
              novelService,
              sourcesEnabled: () =>
                  ref.read(additionalProvidersEnabledProvider),
            )
            ..sourceId = novelSourceFor(
              ref.read(additionalProvidersEnabledProvider),
              ref.read(selectedNovelSourceProvider),
            );
      // The config JSON picks the catalog: "success" -> the online source
      // chosen in the language selector, anything else (failure, invalid,
      // offline) -> Default catalog.
      ref.listen<AsyncValue<bool>>(providerAccessProvider, (previous, next) {
        if (next.isLoading) return;
        final id = novelSourceFor(
          next.valueOrNull ?? false,
          ref.read(selectedNovelSourceProvider),
        );
        if (notifier.sourceId != id || (previous?.isLoading ?? true)) {
          // Defer so additionalProvidersEnabledProvider has caught up with
          // the new access value before the source switch checks it.
          Future.microtask(() {
            if (notifier.mounted) notifier.selectSource(id);
          });
        }
      });
      ref.listen<String>(selectedNovelSourceProvider, (previous, next) {
        // Before the config answers, the access listener above loads the
        // right catalog; after it, only online catalogs follow the selector.
        if (ref.read(providerAccessProvider).isLoading) return;
        final id = novelSourceFor(
          ref.read(additionalProvidersEnabledProvider),
          next,
        );
        if (notifier.sourceId != id && notifier.mounted) {
          notifier.selectSource(id);
        }
      });
      return notifier;
    });

String novelSourceFor(bool enabled, [String? online]) =>
    enabled ? (online ?? onlineNovelSources.first.key) : 'legacy';

/// The online novel catalog (language) picked by the user, kept across
/// launches. Only used when the config enables the extra sources.
final selectedNovelSourceProvider =
    StateNotifierProvider<SelectedNovelSourceNotifier, String>(
      (ref) => SelectedNovelSourceNotifier(),
    );

class SelectedNovelSourceNotifier extends StateNotifier<String> {
  SelectedNovelSourceNotifier() : super(onlineNovelSources.first.key) {
    _restore();
  }

  static const _prefsKey = 'selected_online_novel_source';

  Future<void> _restore() async {
    try {
      final saved = (await SharedPreferences.getInstance()).getString(
        _prefsKey,
      );
      if (mounted && saved != null && onlineSourceByKey(saved) != null) {
        state = saved;
      }
    } catch (_) {
      // No stored choice (or no plugin in tests): keep the default.
    }
  }

  Future<void> select(String key) async {
    if (onlineSourceByKey(key) == null || key == state) return;
    state = key;
    try {
      await (await SharedPreferences.getInstance()).setString(_prefsKey, key);
    } catch (_) {}
  }
}

class BrowseNotifier extends StateNotifier<AsyncValue<List<Novel>>> {
  final NovelService _novelService;
  List<Novel> _allNovels = [];
  String sourceId = 'legacy';
  String _query = '';
  int _page = 1;
  int _request = 0;
  bool hasMore = false;
  bool _loadingMore = false;
  String? _sortBy;
  String _currentFilter = AppConstants.filterAll;

  BrowseNotifier(this._novelService, {bool Function()? sourcesEnabled})
    : _sourcesEnabled = sourcesEnabled ?? (() => true),
      super(const AsyncValue.loading());
  final bool Function() _sourcesEnabled;

  Future<void> selectSource(String id) async {
    sourceId = id == 'legacy' || _sourcesEnabled() ? id : 'legacy';
    _query = '';
    await loadNovels();
  }

  Future<void> loadNovels() async {
    final request = ++_request;
    _page = 1;
    _loadingMore = false;
    state = const AsyncValue.loading();
    try {
      final result = await _novelService.getSourceNovels(
        sourceId,
        query: _query,
        category: _siteCategory,
      );
      if (!mounted || request != _request) return;
      _allNovels = result.$1;
      hasMore = result.$2;
      _applyCurrentFilter();
    } catch (e, stack) {
      if (mounted && request == _request) state = AsyncValue.error(e, stack);
    }
  }

  Future<void> loadMore() async {
    if (_loadingMore || !hasMore) return;
    _loadingMore = true;
    final request = _request;
    try {
      final result = await _novelService.getSourceNovels(
        sourceId,
        page: _page + 1,
        query: _query,
        category: _siteCategory,
      );
      if (!mounted || request != _request) return;
      _page++;
      final ids = _allNovels.map((n) => n.id).toSet();
      final additions = result.$1.where((n) => ids.add(n.id)).toList();
      hasMore = result.$2 && additions.isNotEmpty;
      _allNovels = [..._allNovels, ...additions];
      _applyCurrentFilter();
    } finally {
      if (request == _request) _loadingMore = false;
    }
  }

  /// Online sources filter categories on the site (genre search), so the
  /// list is reloaded; the legacy catalog is filtered here by its tags.
  bool get _filtersOnSite => onlineSourceByKey(sourceId) != null;
  String get _siteCategory =>
      _filtersOnSite ? _currentFilter : AppConstants.filterAll;

  void filterNovels(String filter) {
    if (filter == _currentFilter) return;
    _currentFilter = filter;
    if (_filtersOnSite) {
      loadNovels();
    } else {
      _applyCurrentFilter();
    }
  }

  void _applyCurrentFilter() {
    print(
      'BrowseNotifier: _applyCurrentFilter called with filter: $_currentFilter',
    );

    List<Novel> filteredNovels = _allNovels;

    switch (_filtersOnSite ? AppConstants.filterAll : _currentFilter) {
      case AppConstants.filterDramatic:
        filteredNovels = _allNovels
            .where(
              (novel) =>
                  novel.tags.any((tag) => tag.toLowerCase() == 'dramatic'),
            )
            .toList();
        break;
      case AppConstants.filterRevenge:
        filteredNovels = _allNovels
            .where(
              (novel) =>
                  novel.tags.any((tag) => tag.toLowerCase() == 'revenge'),
            )
            .toList();
        break;
      case AppConstants.filterLove:
        filteredNovels = _allNovels
            .where(
              (novel) => novel.tags.any((tag) {
                final lowerTag = tag.toLowerCase();
                return lowerTag == 'love' ||
                    lowerTag == 'true love' ||
                    lowerTag == 'in love' ||
                    lowerTag == 'sad love';
              }),
            )
            .toList();
        break;
      case AppConstants.filterRomantic:
        filteredNovels = _allNovels
            .where(
              (novel) =>
                  novel.tags.any((tag) => tag.toLowerCase() == 'romantic'),
            )
            .toList();
        break;
      case AppConstants.filterMystery:
        filteredNovels = _allNovels
            .where(
              (novel) =>
                  novel.tags.any((tag) => tag.toLowerCase() == 'mystery'),
            )
            .toList();
        break;
      case AppConstants.filterDrama:
        filteredNovels = _allNovels
            .where(
              (novel) => novel.tags.any((tag) => tag.toLowerCase() == 'drama'),
            )
            .toList();
        break;
      case AppConstants.filterAll:
      default:
        filteredNovels = _allNovels;
        break;
    }

    print('BrowseNotifier: Filtered novels count: ${filteredNovels.length}');
    state = AsyncValue.data(filteredNovels);
    if (_sortBy != null) sortNovels(_sortBy!);
    print('BrowseNotifier: State updated with ${filteredNovels.length} novels');
  }

  void sortNovels(String sortBy) {
    _sortBy = sortBy;
    state.whenData((novels) {
      List<Novel> sortedNovels = List.from(novels);

      switch (sortBy) {
        case AppConstants.sortPopular:
          sortedNovels.sort((a, b) => b.views.compareTo(a.views));
          break;
        case AppConstants.sortLatest:
          sortedNovels.sort((a, b) => b.lastUpdated.compareTo(a.lastUpdated));
          break;
        case AppConstants.sortRating:
          sortedNovels.sort((a, b) => b.rating.compareTo(a.rating));
          break;
        case AppConstants.sortViews:
          sortedNovels.sort((a, b) => b.views.compareTo(a.views));
          break;
      }

      state = AsyncValue.data(sortedNovels);
    });
  }

  Future<void> searchNovels(String query) async {
    _query = query.trim();
    await loadNovels();
  }

  Future<void> toggleFavorite(String novelId) async {
    // Use the favorites service to toggle
    await FavoritesService.toggleFavorite(novelId);

    state.whenData((novels) {
      final updatedNovels = novels.map((novel) {
        if (novel.id == novelId) {
          return novel.copyWith(isFavorite: !novel.isFavorite);
        }
        return novel;
      }).toList();
      state = AsyncValue.data(updatedNovels);
    });
  }

  Future<void> addToLibrary(Novel novel) async {
    // Use the shared library service
    await LibraryService.addToLibrary(novel.id);
    // Refresh the browse state to update UI
    _applyCurrentFilter();
  }

  Future<void> removeFromLibrary(Novel novel) async {
    // Use the shared library service
    await LibraryService.removeFromLibrary(novel.id);
    // Refresh the browse state to update UI
    _applyCurrentFilter();
  }
}
