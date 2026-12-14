import 'package:flutter_test/flutter_test.dart';
import 'package:tachomi_novel/core/manga/providers/like_manga_provider.dart';
import 'package:tachomi_novel/core/manga/providers/like_manga_ar_provider.dart';
import 'package:tachomi_novel/core/services/manga_service.dart';
import 'package:tachomi_novel/features/manga/providers/manga_providers.dart';

void main() {
  test('English source supports route-safe IDs, details, sorted chapters and reader headers', () async {
    final requests = <Uri>[];
    final provider = LikeMangaProvider(fetcher: (uri) async {
      requests.add(uri);
      if (uri.path.contains('chapter-')) {
        return '<div class="page-chapter"><img data-src="https://cdn.test/page.jpg"></div>';
      }
      if (uri.path == '/manga/title') {
        return '<h1 id="title-detail-manga">Title</h1><div id="summary_shortened">Story</div>'
          '<div class="list-chapter"><div class="wp-manga-chapter">'
          '<a href="/manga/title/chapter-2">Chapter 2</a><a href="/manga/title/chapter-1">Chapter 1</a></div></div>';
      }
      return '<div class="video position-relative"><div class="title-manga"><a href="/manga/title">Title</a></div><img src="/cover.jpg"></div>';
    });
    final service = MangaService(providers: [provider]);
    final mangas = await service.getSourceMangas('LIKEMANGA');
    final id = mangas.single.id;
    expect(id, startsWith('manga-LIKEMANGA-'));
    expect(id.contains('/'), isFalse);
    expect((await service.getMangaById(id))!.description, 'Story');
    final chapters = await service.getChaptersByMangaId(id);
    expect(chapters.map((c) => c.number), [1.0, 2.0]);
    final chapter = (await service.getChapterById(id, chapters.first.id))!;
    expect(chapter.pages, ['https://cdn.test/page.jpg']);
    expect(chapter.headers['Referer'], 'https://likemanga.ink/');
    final fresh = MangaService(providers: [provider]);
    expect((await fresh.getSavedMangas([id])).single.id, id);
    await service.getSourceMangas('LIKEMANGA', offset: 36);
    expect(requests.last.queryParameters['pageNum'], '2');
    await service.searchSourceMangas('LIKEMANGA', ' title ');
    expect(requests.last.queryParameters['q'], 'title');
  });

  test('Arabic source loads catalog, search, details and lazy reader images', () async {
    final requests = <Uri>[];
    final provider = LikeMangaArabicProvider(fetcher: (uri) async {
      requests.add(uri);
      if (uri.path.contains('chapter')) {
        return '<div class="page-break"><img data-src="https://cdn.test/ar.jpg"></div>';
      }
      if (uri.path == '/manga/story/') {
        return '<div class="profile-manga"><div class="post-title"><h1>قصة</h1></div></div>'
          '<div class="wp-manga-chapter"><a href="https://like-manga.net/manga/story/chapter-1/">الفصل 1</a></div>';
      }
      return '<div class="page-item-detail manga c-tabs-item__content"><div class="post-title">'
        '<a href="https://like-manga.net/manga/story/">قصة</a></div><div class="item-thumb tab-thumb">'
        '<img data-src="https://cdn.test/cover.jpg"></div></div>';
    });
    final service = MangaService(providers: [provider]);
    final manga = (await service.getSourceMangas('LIKEMANGANET', offset: 10)).single;
    expect(requests.last.queryParameters['page'], '2');
    expect(manga.title, 'قصة');
    expect((await service.searchSourceMangas('LIKEMANGANET', 'قصة')).single.id, manga.id);
    final chapters = await service.getChaptersByMangaId(manga.id);
    final chapter = (await service.getChapterById(manga.id, chapters.single.id))!;
    expect(chapter.pages, ['https://cdn.test/ar.jpg']);
    expect(chapter.headers['Referer'], 'https://like-manga.net/');
  });

  test('Arabic categories load the site genre pages; others stay local',
      () async {
    final requests = <Uri>[];
    final provider = LikeMangaArabicProvider(fetcher: (uri) async {
      requests.add(uri);
      return '<div class="page-item-detail manga"><div class="post-title">'
          '<a href="https://like-manga.net/manga/${requests.length}/">t</a></div></div>';
    });
    final service = MangaService(providers: [provider]);
    expect(service.filtersOnSite('LIKEMANGANET'), isTrue);
    expect(service.filtersOnSite('legacy'), isFalse);

    await service.getSourceMangas('LIKEMANGANET', category: 'Martial Arts');
    expect(requests.last.toString(),
        startsWith('https://like-manga.net/manga-genre/'));
    expect(requests.last.pathSegments, ['manga-genre', 'فنون-قتاليه', '']);
    expect(requests.last.queryParameters['page'], '1');
    await service.getSourceMangas('LIKEMANGANET', category: 'Murim', offset: 20);
    expect(requests.last.pathSegments, ['manga-genre', 'موريم', '']);
    expect(requests.last.queryParameters['page'], '3');
    await service.getSourceMangas('LIKEMANGANET');
    expect(requests.last.path, '/manga/');

    final notifier = MangaBrowseNotifier(service)..sourceId = 'LIKEMANGANET';
    await notifier.loadMangas();
    final before = requests.length;
    notifier.filterMangas('Drama');
    await Future<void>.delayed(Duration.zero);
    expect(requests, hasLength(before + 1));
    expect(requests.last.pathSegments[1], 'دراما');
    // Site results are shown as-is (they carry no genres to filter on).
    expect(notifier.state.value, hasLength(1));
    notifier.dispose();
  });
}
