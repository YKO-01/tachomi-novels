import '../domain/manga_details.dart';
import '../domain/manga_source.dart';
import '../domain/manga_summary.dart';

abstract class MangaProvider {
  MangaSource get source;
  Future<List<MangaSummary>> getMangaList({required int offset});
  Future<List<MangaSummary>> searchManga({required String query});
  Future<MangaDetails> getMangaDetails({
    required String mangaId,
    MangaSummary? summary,
  });
  Future<ChapterPages> getChapterPages({required String chapterId});
}

/// A provider that can list one genre on the site, so the browse
/// categories work even though its listing cards carry no genres.
abstract class GenreMangaProvider {
  /// Browse category label (as shown in the chips) -> genre on the site.
  Map<String, String> get categoryGenres;

  /// One page of [category]; [offset] counts titles like `getMangaList`.
  Future<List<MangaSummary>> getGenreMangaList({
    required String category,
    required int offset,
  });
}
