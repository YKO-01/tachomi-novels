class MangaSummary {
  const MangaSummary({
    required this.id,
    required this.sourceId,
    required this.sourceName,
    required this.title,
    required this.coverUrl,
    required this.url,
    required this.publicUrl,
    required this.rating,
    required this.tags,
  });
  final String id, sourceId, sourceName, title, coverUrl, url, publicUrl;
  final double rating;
  final List<String> tags;
}
