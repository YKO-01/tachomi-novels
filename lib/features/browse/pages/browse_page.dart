import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tachomi_novel/const.dart';
import '../../../core/models/novel.dart';
import '../../../core/novel/novel_sources.dart';
import '../../../core/services/provider_access_service.dart';
import '../../../shared/widgets/paginated_grid.dart';
import '../../../core/services/library_service.dart';
import '../../../shared/widgets/novel_card.dart';
import '../../../shared/widgets/filter_chip.dart' as custom;
import '../../../shared/constants/app_constants.dart';
import '../../../shared/widgets/content_type_toggle.dart';
import '../../../core/providers/content_type_provider.dart';
import '../../manga/pages/manga_browse_view.dart';
import '../../manga/providers/manga_providers.dart';
import '../providers/browse_provider.dart';

class BrowsePage extends ConsumerStatefulWidget {
  const BrowsePage({super.key});

  @override
  ConsumerState<BrowsePage> createState() => _BrowsePageState();
}

class _BrowsePageState extends ConsumerState<BrowsePage> {
  final TextEditingController _searchController = TextEditingController();
  String _selectedFilter = AppConstants.filterAll;
  String _selectedSort = AppConstants.sortPopular;

  @override
  void initState() {
    super.initState();
    // Load novels when page initializes
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // While the config JSON is still loading, the provider listener loads
      // the right catalog once the result arrives.
      if (!ref.read(providerAccessProvider).isLoading) {
        ref.read(browseNotifierProvider.notifier).loadNovels();
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final browseState = ref.watch(browseNotifierProvider);
    final contentType = ref.watch(contentTypeProvider);
    final theme = Theme.of(context);

    print('BrowsePage: Building with state: $browseState');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Updates'),
        actions: [
          const ContentTypeToggle(),
          // IconButton(
          //   icon: const Icon(Icons.cloud_download),
          //   tooltip: 'Scrape Novels',
          //   onPressed: () async {
          //     final novel = await Navigator.push<Novel>(
          //       context,
          //       MaterialPageRoute(
          //         builder: (context) => const ScrapeNovelsPage(),
          //       ),
          //     );
          //     // Handle selected novel if returned
          //     if (novel != null && context.mounted) {
          //       // Could add to library or navigate to details
          //       context.push('/novel-details/${novel.id}');
          //     }
          //   },
          // ),
          IconButton(
            icon: const Icon(Icons.search),
            onPressed: _showSearchDialog,
          ),
          IconButton(icon: const Icon(Icons.sort), onPressed: _showSortDialog),
        ],
      ),
      body: contentType == ContentType.manga
          ? const MangaBrowseView()
          : Column(
              children: [
                // Filter Chips
                Container(
                  height: 60,
                  padding: const EdgeInsets.symmetric(
                    vertical: AppConstants.spacingS,
                  ),
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppConstants.spacingM,
                    ),
                    children: [
                      if (ref.watch(additionalProvidersEnabledProvider)) ...[
                        ..._buildSourceChips(),
                        const VerticalDivider(
                          width: AppConstants.spacingL,
                          indent: AppConstants.spacingS,
                          endIndent: AppConstants.spacingS,
                        ),
                      ],
                      ..._buildCategoryChips(),
                    ],
                  ),
                ),

                // Novels Grid
                Expanded(
                  child: browseState.when(
                    data: (novels) => _buildNovelsGrid(novels),
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (error, stack) => Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.error_outline,
                            size: 64,
                            color: theme.colorScheme.error,
                          ),
                          const SizedBox(height: AppConstants.spacingM),
                          Text(
                            'Failed to load novels',
                            style: theme.textTheme.headlineSmall,
                          ),
                          const SizedBox(height: AppConstants.spacingS),
                          Text(
                            error.toString(),
                            style: theme.textTheme.bodyMedium,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: AppConstants.spacingM),
                          ElevatedButton(
                            onPressed: () {
                              ref
                                  .read(browseNotifierProvider.notifier)
                                  .loadNovels();
                            },
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildNovelsGrid(List<Novel> novels) {
    if (novels.isEmpty && !ref.read(browseNotifierProvider.notifier).hasMore) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.explore_outlined, size: 64, color: Colors.grey),
            SizedBox(height: AppConstants.spacingM),
            Text(
              'No novels found',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w500,
                color: Colors.grey,
              ),
            ),
            SizedBox(height: AppConstants.spacingS),
            Text(
              'Try adjusting your filters or search terms',
              style: TextStyle(fontSize: 14, color: Colors.grey),
            ),
          ],
        ),
      );
    }

    return PaginatedGrid(
      key: ValueKey(ref.read(browseNotifierProvider.notifier).sourceId),
      hasMore: () => ref.read(browseNotifierProvider.notifier).hasMore,
      loadMore: () => ref.read(browseNotifierProvider.notifier).loadMore(),
      itemCount: novels.length,
      itemBuilder: (context, index) {
        final novel = novels[index];
        return NovelCard(
          novel: novel,
          onTap: () {
            gAds.interInstance.showInterstitialAd();
            _navigateToNovelDetails(novel.id);
          },
          onLongPress: () => _showNovelOptions(novel),
        );
      },
    );
  }

  /// Browse categories. For online sources they become a genre search on
  /// the site (see `OnlineNovelSource.categoryGenres`).
  List<Widget> _buildCategoryChips() {
    return [
      custom.FilterChip(
        label: AppConstants.filterAll,
        isSelected: _selectedFilter == AppConstants.filterAll,
        onTap: () => _onFilterChanged(AppConstants.filterAll),
      ),
      const SizedBox(width: AppConstants.spacingS),
      custom.FilterChip(
        label: AppConstants.filterDramatic,
        isSelected: _selectedFilter == AppConstants.filterDramatic,
        onTap: () => _onFilterChanged(AppConstants.filterDramatic),
      ),
      const SizedBox(width: AppConstants.spacingS),
      custom.FilterChip(
        label: AppConstants.filterRevenge,
        isSelected: _selectedFilter == AppConstants.filterRevenge,
        onTap: () => _onFilterChanged(AppConstants.filterRevenge),
      ),
      const SizedBox(width: AppConstants.spacingS),
      custom.FilterChip(
        label: AppConstants.filterLove,
        isSelected: _selectedFilter == AppConstants.filterLove,
        onTap: () => _onFilterChanged(AppConstants.filterLove),
      ),
      const SizedBox(width: AppConstants.spacingS),
      custom.FilterChip(
        label: AppConstants.filterRomantic,
        isSelected: _selectedFilter == AppConstants.filterRomantic,
        onTap: () => _onFilterChanged(AppConstants.filterRomantic),
      ),
    ];
  }

  /// One chip per online catalog (English / Arabic).
  List<Widget> _buildSourceChips() {
    final selected = ref.watch(selectedNovelSourceProvider);
    return [
      for (final source in onlineNovelSources) ...[
        if (source != onlineNovelSources.first)
          const SizedBox(width: AppConstants.spacingS),
        custom.FilterChip(
          label: source.label,
          isSelected: selected == source.key,
          onTap: () {
            _searchController.clear();
            ref.read(selectedNovelSourceProvider.notifier).select(source.key);
          },
        ),
      ],
    ];
  }

  void _onFilterChanged(String filter) {
    setState(() {
      _selectedFilter = filter;
    });
    ref.read(browseNotifierProvider.notifier).filterNovels(filter);
  }

  void _navigateToNovelDetails(String novelId) {
    // Navigation will be handled by the router
    context.push('/novel-details/$novelId');
  }

  void _showNovelOptions(Novel novel) {
    showModalBottomSheet(
      context: context,
      builder: (context) => Container(
        padding: const EdgeInsets.all(AppConstants.spacingM),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Consumer(
              builder: (context, ref, child) {
                final isInLibraryAsync = ref.watch(
                  isNovelInLibraryProvider(novel.id),
                );
                return isInLibraryAsync.when(
                  data: (isInLibrary) => ListTile(
                    leading: Icon(
                      isInLibrary ? Icons.remove_circle : Icons.library_add,
                    ),
                    title: Text(
                      isInLibrary ? 'Remove from Library' : 'Add to Library',
                    ),
                    onTap: () {
                      Navigator.pop(context);
                      if (isInLibrary) {
                        _removeFromLibrary(novel);
                      } else {
                        _addToLibrary(novel);
                      }
                    },
                  ),
                  loading: () => ListTile(
                    leading: const CircularProgressIndicator(),
                    title: const Text('Loading...'),
                  ),
                  error: (error, stack) => ListTile(
                    leading: const Icon(Icons.error),
                    title: const Text('Error'),
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.favorite_border),
              title: Text(
                novel.isFavorite ? 'Remove from Favorites' : 'Add to Favorites',
              ),
              onTap: () {
                Navigator.pop(context);
                ref
                    .read(browseNotifierProvider.notifier)
                    .toggleFavorite(novel.id);
              },
            ),
            ListTile(
              leading: const Icon(Icons.info_outline),
              title: const Text('View Details'),
              onTap: () {
                Navigator.pop(context);
                _navigateToNovelDetails(novel.id);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _addToLibrary(Novel novel) {
    // Add novel to library
    ref.read(browseNotifierProvider.notifier).addToLibrary(novel);

    // Show success message
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${novel.title} added to library'),
        duration: const Duration(seconds: 2),
        action: SnackBarAction(
          label: 'View Library',
          onPressed: () {
            context.go(AppConstants.routeLibrary);
          },
        ),
      ),
    );
  }

  void _removeFromLibrary(Novel novel) {
    // Remove novel from library
    ref.read(browseNotifierProvider.notifier).removeFromLibrary(novel);

    // Show success message
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${novel.title} removed from library'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _showSearchDialog() {
    final isManga = ref.read(contentTypeProvider) == ContentType.manga;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(isManga ? 'Search Manga' : 'Search Novels'),
        content: TextField(
          controller: _searchController,
          decoration: InputDecoration(
            hintText: isManga
                ? 'Enter manga title or genre...'
                : 'Enter novel title or author...',
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              if (isManga) {
                ref
                    .read(mangaBrowseNotifierProvider.notifier)
                    .searchMangas(_searchController.text);
              } else {
                ref
                    .read(browseNotifierProvider.notifier)
                    .searchNovels(_searchController.text);
              }
            },
            child: const Text('Search'),
          ),
        ],
      ),
    );
  }

  void _applySort(String sortBy) {
    if (ref.read(contentTypeProvider) == ContentType.manga) {
      ref.read(mangaBrowseNotifierProvider.notifier).sortMangas(sortBy);
    } else {
      ref.read(browseNotifierProvider.notifier).sortNovels(sortBy);
    }
  }

  void _showSortDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sort By'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RadioListTile<String>(
              title: const Text('Popular'),
              value: AppConstants.sortPopular,
              groupValue: _selectedSort,
              onChanged: (value) {
                setState(() {
                  _selectedSort = value!;
                });
                Navigator.pop(context);
                _applySort(value!);
              },
            ),
            RadioListTile<String>(
              title: const Text('Latest'),
              value: AppConstants.sortLatest,
              groupValue: _selectedSort,
              onChanged: (value) {
                setState(() {
                  _selectedSort = value!;
                });
                Navigator.pop(context);
                _applySort(value!);
              },
            ),
            RadioListTile<String>(
              title: const Text('Rating'),
              value: AppConstants.sortRating,
              groupValue: _selectedSort,
              onChanged: (value) {
                setState(() {
                  _selectedSort = value!;
                });
                Navigator.pop(context);
                _applySort(value!);
              },
            ),
            RadioListTile<String>(
              title: const Text('Views'),
              value: AppConstants.sortViews,
              groupValue: _selectedSort,
              onChanged: (value) {
                setState(() {
                  _selectedSort = value!;
                });
                Navigator.pop(context);
                _applySort(value!);
              },
            ),
          ],
        ),
      ),
    );
  }
}
