import 'manga_summary.dart';

class MangaDetails {
  const MangaDetails({
    required this.summary,
    required this.description,
    required this.authors,
    required this.chapters,
  });
  final MangaSummary summary;
  final String description;
  final List<String> authors;
  final List<MangaChapter> chapters;
}

class MangaChapter {
  const MangaChapter({
    required this.id,
    required this.title,
    required this.number,
    required this.volume,
    required this.scanlator,
  });
  final String id, title, scanlator;
  final double number;
  final int volume;
}

class ChapterPages {
  const ChapterPages({required this.urls, required this.headers});
  final List<String> urls;
  final Map<String, String> headers;
}
