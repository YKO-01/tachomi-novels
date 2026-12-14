// Dart port of app.shosetsu.lib.Novel (kotlin-lib).

/// Status of a novel. Mirrors `Novel.Status`.
enum NovelStatus {
  publishing(0, 'Publishing'),
  completed(1, 'Completed'),
  paused(2, 'Paused'),
  unknown(-1, 'Unknown');

  const NovelStatus(this.key, this.title);
  final int key;
  final String title;

  static NovelStatus fromKey(int key) =>
      values.firstWhere((s) => s.key == key, orElse: () => unknown);
}

/// The format of the content returned by [NovelSource.getPassage].
enum ChapterType {
  /// Plain text, no formatting.
  string(0, 'txt'),

  /// A full HTML page.
  html(1, 'html');

  const ChapterType(this.key, this.fileExtension);
  final int key;
  final String fileExtension;
}

/// Which kind of URL is being expanded / shrunk.
enum UrlType { novel, chapter }

/// A chapter of a novel. Mirrors `Novel.Chapter`.
class NovelChapter {
  NovelChapter({
    required this.title,
    required this.link,
    this.release = '',
    this.order = 0,
    this.sourceId,
  });

  /// Chapter title.
  final String title;

  /// Shrunk link to the chapter; pass it to [NovelSource.getPassage].
  final String link;

  /// Release date as displayed by the site, may be empty.
  final String release;

  /// Absolute order of the chapter, used for sorting.
  final double order;

  /// Optional id of the chapter provided by the site.
  final int? sourceId;

  Map<String, Object?> toJson() => {
        'title': title,
        'link': link,
        'release': release,
        'order': order,
        'sourceId': sourceId,
      };

  @override
  String toString() => 'NovelChapter($order, $title, $link)';
}

/// Information about a novel. Mirrors `Novel.Info`.
///
/// In listings / search results only [title], [link] and [imageUrl] are
/// filled; call [NovelSource.parseNovel] to get the rest.
class NovelInfo {
  NovelInfo({
    this.title = '',
    this.link = '',
    this.imageUrl = '',
    this.language = '',
    this.description = '',
    this.status = NovelStatus.unknown,
    this.alternativeTitles = const [],
    this.tags = const [],
    this.genres = const [],
    this.authors = const [],
    this.artists = const [],
    this.chapters = const [],
    this.chapterCount,
    this.wordCount,
    this.commentCount,
    this.viewCount,
    this.favoriteCount,
  });

  String title;

  /// Shrunk link to the novel; pass it to [NovelSource.parseNovel].
  String link;
  String imageUrl;
  String language;
  String description;
  NovelStatus status;
  List<String> alternativeTitles;
  List<String> tags;
  List<String> genres;
  List<String> authors;
  List<String> artists;
  List<NovelChapter> chapters;
  int? chapterCount;
  int? wordCount;
  int? commentCount;
  int? viewCount;
  int? favoriteCount;

  Map<String, Object?> toJson() => {
        'title': title,
        'link': link,
        'imageUrl': imageUrl,
        'language': language,
        'description': description,
        'status': status.name,
        'alternativeTitles': alternativeTitles,
        'tags': tags,
        'genres': genres,
        'authors': authors,
        'artists': artists,
        'chapters': chapters.map((c) => c.toJson()).toList(),
        'chapterCount': chapterCount,
        'wordCount': wordCount,
        'commentCount': commentCount,
        'viewCount': viewCount,
        'favoriteCount': favoriteCount,
      };

  @override
  String toString() => 'NovelInfo($title, $link)';
}
