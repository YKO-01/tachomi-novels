import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tachomi_novel/core/novel/providers/royalroad_provider.dart';
import 'package:tachomi_novel/core/services/novel_service.dart';
import 'package:tachomi_novel/features/browse/providers/browse_provider.dart';

const nav = '<a href="/fictions/latest-updates">Fictions</a>';
String catalog(int id, {bool next = false}) =>
    '$nav<div class="fiction-list-item">'
    '<div class="fiction-title"><a href="/fiction/$id/story">Story $id</a></div>'
    '<img src="/cover.jpg"><span class="fiction-tag">Fantasy</span></div>'
    '${next ? '<ul class="pagination"><li><a href="?page=2">Next</a></li></ul>' : ''}';
const detail =
    '$nav<h1>Story</h1><div class="description"><div class="hidden-content">'
    '<p>First paragraph.</p><p>Second paragraph.</p></div></div>'
    '<div class="fic-title"><a href="/profile/1">Author</a></div>'
    '<div id="chapters"><div class="chapter-row"><a href="/fiction/1/story/chapter/9/first">First</a>'
    '<time datetime="2026-10-01T12:00:00Z"></time></div></div>';
const content =
    '$nav<h1>First</h1><style>.secret { display: none; }</style>'
    '<div class="chapter-content"><p>Hello <span class="secret">invisible</span>reader.</p>'
    '<p>Second line.</p><p hidden>hidden text</p></div>';

void main() {
  late Dio dio;
  late List<RequestOptions> requests;
  setUp(() {
    requests = [];
    dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          requests.add(request);
          final uri = request.uri;
          final body = uri.path.contains('/chapter/')
              ? content
              : uri.path.startsWith('/fiction/')
              ? detail
              : catalog(
                  uri.queryParameters['page'] == '2' ? 2 : 1,
                  next: uri.queryParameters['page'] != '2',
                );
          handler.resolve(
            Response(requestOptions: request, statusCode: 200, data: body),
          );
        },
      ),
    );
  });

  test(
    'RoyalRoad routes, saved IDs, detail and reader text survive a new service',
    () async {
      final provider = RoyalRoadProvider(client: dio);
      final service = NovelService(royalRoad: provider);
      final page = await service.getSourceNovels('royalroad');
      expect(page.$2, isTrue);
      final id = page.$1.single.id;
      expect(id.contains('/'), isFalse);
      final novel = (await service.getNovelById(id))!;
      expect(novel.author, 'Author');
      expect(novel.description, 'First paragraph.\n\nSecond paragraph.');
      final chapters = await service.getChaptersByNovelId(id);
      final chapter = await service.loadChapterContent(chapters.single);
      expect(chapter.content, 'Hello reader.\n\nSecond line.');
      expect(chapter.wordCount, 4);
      expect(chapter.id.contains('/'), isFalse);
      final reopened = NovelService(royalRoad: provider);
      expect((await reopened.getSavedNovels([id])).single.title, 'Story');
      await service.getSourceNovels('royalroad', page: 2, query: ' dragon ');
      expect(requests.last.uri.queryParameters['page'], '2');
      expect(requests.last.uri.queryParameters['title'], 'dragon');
    },
  );

  test('RoyalRoad browse appends pages and stops at the last page', () async {
    final notifier = BrowseNotifier(
      NovelService(royalRoad: RoyalRoadProvider(client: dio)),
    );
    addTearDown(notifier.dispose);
    await notifier.selectSource('royalroad');
    expect(notifier.state.asData!.value.length, 1);
    expect(notifier.hasMore, isTrue);
    await Future.wait([notifier.loadMore(), notifier.loadMore()]);
    expect(notifier.state.asData!.value.length, 2);
    expect(notifier.hasMore, isFalse);
    expect(requests.length, 2);
    await notifier.searchNovels('dragon');
    await notifier.loadMore();
    expect(requests.last.uri.queryParameters['title'], 'dragon');
  });
}
