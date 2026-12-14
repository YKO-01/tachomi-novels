import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tachomi_novel/core/services/provider_access_service.dart';
import 'package:tachomi_novel/core/services/novel_service.dart';
import 'package:tachomi_novel/core/novel/novel_sources.dart';
import 'package:tachomi_novel/core/services/manga_service.dart';
import 'package:tachomi_novel/core/models/novel.dart';
import 'package:tachomi_novel/core/models/manga.dart';
import 'package:tachomi_novel/core/models/novel_history.dart';
import 'package:tachomi_novel/features/history/providers/history_provider.dart';
import 'package:tachomi_novel/features/browse/providers/browse_provider.dart';
import 'package:tachomi_novel/features/manga/providers/manga_providers.dart';

class CatalogNovels extends NovelService {
  @override
  Future<(List<Novel>, bool)> getSourceNovels(
    String source, {
    int page = 1,
    String query = '',
    String category = 'All',
  }) async => (<Novel>[], false);
}

class CatalogMangas extends MangaService {
  @override
  Future<List<Manga>> getSourceMangas(
    String sourceId, {
    int offset = 0,
    String category = 'All',
  }) async => [];
}

void main() {
  test(
    'Only data success enables sources; failures and invalid JSON disable them',
    () async {
      for (final entry in [
        ('{"data":"success"}', 200, true),
        ('{"data":"failure"}', 200, false),
        ('{"data":"unknown"}', 200, false),
        ('{"status":"success"}', 200, false),
        ('{"data":true}', 200, false),
        ('[]', 200, false),
        ('<html>Sign in</html>', 200, false),
        ('{"data":"success"}', 403, false),
      ]) {
        final service = ProviderAccessService(
          client: MockClient((request) async {
            expect(
              request.url.queryParameters['id'],
              '1BUiRtSBOHAOvH5YhBpzdXdxqBdEG0fAQ',
            );
            return http.Response(entry.$1, entry.$2);
          }),
        );
        expect(await service.check(), entry.$3);
        service.close();
      }
      final service = ProviderAccessService(
        client: MockClient((_) async => throw http.ClientException('offline')),
      );
      expect(await service.check(), isFalse);
      service.close();
    },
  );

  test(
    'Pending config defaults off; a single successful fetch enables all catalogs',
    () async {
      final pending = Completer<http.Response>();
      var calls = 0;
      final service = ProviderAccessService(
        client: MockClient((_) {
          calls++;
          return pending.future;
        }),
      );
      final container = ProviderContainer(
        overrides: [providerAccessServiceProvider.overrideWithValue(service)],
      );
      addTearDown(() {
        container.dispose();
        service.close();
      });
      expect(container.read(additionalProvidersEnabledProvider), isFalse);
      expect(container.read(mangaServiceProvider).providers, isEmpty);
      pending.complete(http.Response('{"data":"success"}', 200));
      expect(await container.read(providerAccessProvider.future), isTrue);
      expect(container.read(additionalProvidersEnabledProvider), isTrue);
      expect(container.read(mangaServiceProvider).providers.length, 2);
      expect(calls, 1);
    },
  );

  test(
    'Revoking access returns both active source selections to Default catalog',
    () async {
      var enabled = true;
      final service = ProviderAccessService(
        client: MockClient(
          (_) async => http.Response(
            '{"data":"${enabled ? 'success' : 'failure'}"}',
            200,
          ),
        ),
      );
      final container = ProviderContainer(
        overrides: [
          providerAccessServiceProvider.overrideWithValue(service),
          novelServiceProvider.overrideWithValue(CatalogNovels()),
          mangaServiceProvider.overrideWithValue(CatalogMangas()),
        ],
      );
      addTearDown(() {
        container.dispose();
        service.close();
      });
      await container.read(providerAccessProvider.future);
      final novels = container.read(browseNotifierProvider.notifier);
      final mangas = container.read(mangaBrowseNotifierProvider.notifier);
      await novels.selectSource('lnheaven');
      await mangas.selectSource('LIKEMANGA');
      expect(novels.sourceId, 'lnheaven');
      expect(mangas.sourceId, 'LIKEMANGA');
      enabled = false;
      container.invalidate(providerAccessProvider);
      await container.read(providerAccessProvider.future);
      container.read(additionalProvidersEnabledProvider);
      expect(novels.sourceId, 'legacy');
      expect(mangas.sourceId, 'legacy');
      await novels.selectSource('lnheaven');
      await mangas.selectSource('LIKEMANGANET');
      expect(novels.sourceId, 'legacy');
      expect(mangas.sourceId, 'legacy');
    },
  );

  test(
    'Catalogs follow the config: success -> Like Manga Arabic / Light Novel Heaven, failure -> Default',
    () async {
      for (final entry in [
        ('{"data":"success"}', 'LIKEMANGANET', 'lnheaven'),
        ('{"data":"failure"}', 'legacy', 'legacy'),
      ]) {
        final pending = Completer<http.Response>();
        final service = ProviderAccessService(
          client: MockClient((_) => pending.future),
        );
        final container = ProviderContainer(
          overrides: [
            providerAccessServiceProvider.overrideWithValue(service),
            mangaServiceProvider.overrideWithValue(CatalogMangas()),
            novelServiceProvider.overrideWithValue(CatalogNovels()),
          ],
        );
        final mangas = container.read(mangaBrowseNotifierProvider.notifier);
        final novels = container.read(browseNotifierProvider.notifier);
        expect(mangas.sourceId, 'legacy');
        expect(novels.sourceId, 'legacy');
        pending.complete(http.Response(entry.$1, 200));
        await container.read(providerAccessProvider.future);
        await Future<void>.delayed(Duration.zero);
        expect(mangas.sourceId, entry.$2);
        expect(novels.sourceId, entry.$3);
        container.dispose();
        service.close();
      }
    },
  );

  test('Disabled services block direct requests to extra providers', () async {
    final mangas = MangaService(sourcesEnabled: () => false);
    final novels = NovelService(sourcesEnabled: () => false);
    expect(mangas.providers, isEmpty);
    await expectLater(mangas.getSourceMangas('LIKEMANGA'), throwsStateError);
    await expectLater(
      mangas.searchSourceMangas('LIKEMANGANET', 'title'),
      throwsStateError,
    );
    await expectLater(novels.getSourceNovels('lnheaven'), throwsStateError);
    await expectLater(
      novels.getNovelById(onlineNovelSources.first.idFor('some-novel/')),
      throwsStateError,
    );
    expect(
      await novels.getSavedNovels([onlineNovelSources.last.idFor('x/')]),
      isEmpty,
    );
  });

  test('Failure hides provider entries from History, success shows them', () async {
    NovelHistory entry(String id) => NovelHistory(
      id: id,
      novelId: id,
      novelTitle: id,
      author: '',
      coverUrl: '',
      lastRead: DateTime(2026),
      lastChapterId: 'c',
      lastChapterTitle: 'c',
      lastChapterNumber: 1,
    );
    final all = [
      entry('luna-lola'),
      entry('manga-solo'),
      entry(onlineNovelSources.first.idFor('a/')),
      entry(onlineNovelSources.last.idFor('b/')),
      entry('manga-LIKEMANGANET-aHR0cHM6Ly94Lw'),
      entry('royalroad-abc'),
    ];
    for (final (data, count) in [('failure', 2), ('success', 6)]) {
      final service = ProviderAccessService(
        client: MockClient(
          (_) async => http.Response('{"data":"$data"}', 200),
        ),
      );
      final container = ProviderContainer(
        overrides: [
          providerAccessServiceProvider.overrideWithValue(service),
          historyProvider.overrideWith((ref) => _TestHistory()),
        ],
      );
      await container.read(providerAccessProvider.future);
      final history =
          container.read(historyProvider.notifier) as _TestHistory;
      await pumpEventQueue(); // let the initial (empty) load finish
      history.put(all);
      final shown = container.read(visibleHistoryProvider).value!;
      expect(shown, hasLength(count));
      expect(shown.take(2).map((h) => h.novelId), ['luna-lola', 'manga-solo']);
      expect(container.read(historyCountProvider), count);
      container.dispose();
      service.close();
    }
  });
}

class _TestHistory extends HistoryNotifier {
  void put(List<NovelHistory> items) => state = AsyncValue.data(items);
}
