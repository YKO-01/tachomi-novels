import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tachomi_novel/shared/widgets/paginated_grid.dart';

void main() {
  testWidgets('scroll loads the next page once and retains existing cards', (
    tester,
  ) async {
    var calls = 0;
    final pending = Completer<void>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PaginatedGrid(
            itemCount: 60,
            itemBuilder: (_, index) => Text('Card $index'),
            hasMore: () => calls == 0,
            loadMore: () {
              calls++;
              return pending.future;
            },
          ),
        ),
      ),
    );
    expect(calls, 0);
    final grid = tester.widget<GridView>(find.byType(GridView));
    grid.controller!.jumpTo(grid.controller!.position.maxScrollExtent);
    await tester.pump();
    expect(calls, 1);
    expect(find.text('Card 59'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    grid.controller!.jumpTo(grid.controller!.position.maxScrollExtent);
    await tester.pump();
    expect(calls, 1);
    pending.complete();
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(calls, 1);
  });

  testWidgets(
    'short lists fill the viewport automatically; failures offer retry',
    (tester) async {
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PaginatedGrid(
              itemCount: 1,
              itemBuilder: (_, index) => const Text('Existing card'),
              hasMore: () => calls < 2,
              loadMore: () async {
                calls++;
                if (calls == 1) throw StateError('offline');
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(calls, 1);
      expect(find.text('Existing card'), findsOneWidget);
      await tester.tap(find.text('Could not load more. Retry'));
      await tester.pumpAndSettle();
      expect(calls, 2);
      expect(find.text('Could not load more. Retry'), findsNothing);
    },
  );
}
