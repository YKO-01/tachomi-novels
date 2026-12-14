import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tachomi_novel/core/novel/novel_sources.dart';
import 'package:tachomi_novel/core/novel/shosetsu/shosetsu.dart';
import 'package:tachomi_novel/core/models/novel.dart';
import 'package:tachomi_novel/core/services/novel_service.dart';
import 'package:tachomi_novel/features/browse/providers/browse_provider.dart';

class _RecordingNovels extends NovelService {
  _RecordingNovels(this.calls);
  final List<String> calls;
  @override
  Future<(List<Novel>, bool)> getSourceNovels(
    String source, {
    int page = 1,
    String query = '',
    String category = 'All',
  }) async {
    calls.add('$source/$category');
    return (<Novel>[], false);
  }
}

const listing = '''
<div class="page-listing-item"><a href="https://ar-no.com/novel/%d8%b3%d9%8a%d8%af/" title="سيد">
<img data-src="https://ar-no.com/cover.jpg"></a></div>''';

const detail = '''
<div class="post-title"><h1>سيد <span>HOT</span></h1></div>
<div class="summary_image"><img class="img-responsive" src="https://ar-no.com/big.jpg"></div>
<div class="post-content">
  <div class="author-content"><a>كاتب</a></div>
  <div class="genres-content"><a>أكشن</a><a>خيال</a></div>
</div>
<div class="post-status"><div class="post-content_item"><div class="summary-content">Completed</div></div></div>
<div class="summary__content"><p>وصف الرواية.</p></div>''';

const chapters = '''
<li class="wp-manga-chapter"><a href="https://ar-no.com/novel/%d8%b3%d9%8a%d8%af/2/">الفصل 2</a>
<span class="chapter-release-date">24/10/2025</span></li>
<li class="wp-manga-chapter"><a href="https://ar-no.com/novel/%d8%b3%d9%8a%d8%af/1/">الفصل 1</a>
<span class="chapter-release-date">02/10/2025</span></li>''';

const passage = '''
<div class="c-blog-post"><ol class="breadcrumb"><li class="active">الفصل 1</li></ol>
<div class="text-left"><div class="code-block"><script>ads()</script></div>
<p>السطر الأول.</p><p>السطر&nbsp;الثاني.<br>بعد السطر.</p></div></div>''';

void main() {
  final requests = <String>[];
  final original = SourceHttp.instance;

  setUp(() {
    requests.clear();
    SourceHttp.instance = SourceHttp(
      client: MockClient((request) async {
        final url = Uri.decodeFull(request.url.toString());
        requests.add('${request.method} $url');
        final body = switch (url) {
          _ when url.contains('/novels/page/') => listing,
          _ when url.endsWith('/ajax/chapters/') => chapters,
          _ when url.endsWith('/1/') => passage,
          _ when url.contains('/novel/') => detail,
          _ => '',
        };
        return http.Response.bytes(
          utf8.encode(body),
          200,
          headers: {'content-type': 'text/html; charset=utf-8'},
        );
      }),
    )..cacheDuration = Duration.zero;
  });
  tearDown(() => SourceHttp.instance = original);

  test('Dates from both site formats are parsed', () {
    expect(parseReleaseDate('January 23, 2022'), DateTime(2022, 1, 23));
    expect(parseReleaseDate('02/10/2025'), DateTime(2025, 10, 2));
    expect(parseReleaseDate('2 days ago'), isNull);
  });

  test('Passage HTML becomes plain paragraphs without title or ads', () {
    expect(
      passageToText(
        '<html><body><h1>Title</h1><div class="code-block">ad</div>'
        '<p>One&nbsp;two.</p><p>Three<br>Four</p><script>x()</script></body></html>',
      ),
      'One two.\n\nThree\n\nFour',
    );
  });

  test('ArNovel browse, details, chapters and reading go through the service',
      () async {
    final service = NovelService();
    final arabic = onlineSourceByKey('arnovel')!;

    final (novels, hasMore) = await service.getSourceNovels('arnovel');
    expect(hasMore, isTrue);
    expect(novels.single.title, 'سيد');
    expect(novels.single.coverUrl, 'https://ar-no.com/cover.jpg');
    expect(arabic.owns(novels.single.id), isTrue);
    expect(arabic.linkOf(novels.single.id), '%d8%b3%d9%8a%d8%af/');

    final novel = (await service.getNovelById(novels.single.id))!;
    expect(novel.title, 'سيد');
    expect(novel.author, 'كاتب');
    expect(novel.tags, ['أكشن', 'خيال']);
    expect(novel.description, 'وصف الرواية.');
    expect(novel.status, 'Completed');
    expect(novel.totalChapters, 2);
    expect(novel.lastUpdated, DateTime(2025, 10, 24));

    final list = await service.getChaptersByNovelId(novel.id);
    expect(list.map((c) => c.title), ['الفصل 1', 'الفصل 2']);
    expect(list.first.chapterNumber, 1);
    expect(list.first.publishedAt, DateTime(2025, 10, 2));
    // Details and chapters share one cached request pair.
    expect(requests.where((r) => r.startsWith('GET https://ar-no.com/novel/')),
        hasLength(1));

    final read = await service.loadChapterContent(list.first);
    expect(read.content, 'السطر الأول.\n\nالسطر الثاني.\n\nبعد السطر.');
    expect(read.wordCount, 6);
  });

  test('Categories become a genre search or a title search on the site',
      () async {
    final service = NovelService();
    await service.getSourceNovels('arnovel', category: 'Love');
    await service.getSourceNovels('arnovel', category: 'Revenge');
    await service.getSourceNovels('lnheaven', category: 'Dramatic', page: 2);
    await service.getSourceNovels('lnheaven', category: 'All');
    expect(requests, hasLength(4));
    expect(requests[0], contains('?s=&post_type=wp-manga'));
    expect(requests[0], contains('m_orderby=latest'));
    expect(requests[0], contains('genre[]=رومنسي'));
    expect(requests[1], contains('?s=انتقام&'));
    expect(requests[1], isNot(contains('genre[]')));
    expect(requests[2], startsWith('GET https://lightnovelheaven.com/page/2/'));
    expect(requests[2], contains('genre[]=drama'));
    expect(requests[3],
        'GET https://lightnovelheaven.com/novel-list/page/1/?m_orderby=latest');
  });

  test('Picking a category reloads online sources, filters legacy locally',
      () async {
    final calls = <String>[];
    final notifier = BrowseNotifier(_RecordingNovels(calls))
      ..sourceId = 'arnovel';
    await notifier.loadNovels();
    notifier.filterNovels('Romantic');
    await Future<void>.delayed(Duration.zero);
    notifier.sourceId = 'legacy';
    notifier.filterNovels('Love');
    await Future<void>.delayed(Duration.zero);
    expect(calls, ['arnovel/All', 'arnovel/Romantic']);
    notifier.dispose();
  });

  test('Library entries from the removed RoyalRoad source are skipped',
      () async {
    final service = NovelService();
    final saved = await service.getSavedNovels(['royalroad-abc']);
    expect(saved, isEmpty);
    expect(requests, isEmpty);
  });
}
