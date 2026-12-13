import 'dart:async';

import 'package:MCCompanion/l10n/app_localizations.dart';
import 'package:MCCompanion/services/tracker_api_service.dart';
import 'package:MCCompanion/widgets/tracker_history_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

TrackerHistory history({
  List<int> daily = const [],
  List<int> recent = const [],
}) => TrackerHistory(
  observedDays: daily.length,
  peak: 10,
  average: 5,
  uptime: 90,
  dailyPeaks: daily,
  recentPeaks: recent,
);

Widget chart(
  Future<TrackerHistory?> Function(String) load, {
  String id = 'a',
  Locale locale = const Locale('en'),
}) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Builder(
    builder: (context) => Localizations.override(
      context: context,
      locale: locale,
      delegates: const [AppLocalizations.delegate],
      child: Scaffold(
        body: TrackerHistoryChart(serverId: id, historyLoader: load),
      ),
    ),
  ),
);

void main() {
  testWidgets('failure shows retry and retry loads a chart', (tester) async {
    final retry = Completer<TrackerHistory?>();
    var calls = 0;
    await tester.pumpWidget(
      chart((id) {
        expect(id, 'a');
        return ++calls == 1 ? Future.value(null) : retry.future;
      }),
    );
    await tester.pumpAndSettle();
    expect(find.text('Could not load server history.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Not enough history yet to draw a chart.'), findsNothing);

    await tester.tap(find.text('Try again'));
    await tester.pump();
    expect(calls, 2);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Could not load server history.'), findsNothing);
    retry.complete(history(daily: [1, 2], recent: [3, 4]));
    await tester.pumpAndSettle();
    expect(find.text('Last 30 days'), findsOneWidget);
    expect(find.text('Last 24 hours'), findsNothing);
    expect(find.text('Try again'), findsNothing);
  });

  testWidgets('unexpected future errors show the error state', (tester) async {
    await tester.pumpWidget(chart((_) => Future.error(StateError('failed'))));
    await tester.pumpAndSettle();
    expect(find.text('Could not load server history.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('too few daily and recent samples show the empty state', (
    tester,
  ) async {
    for (final data in [history(), history(daily: [1], recent: [2])]) {
      await tester.pumpWidget(chart((_) async => data));
      await tester.pumpAndSettle();
      expect(
        find.text('Not enough history yet to draw a chart.'),
        findsOneWidget,
      );
      expect(find.text('Try again'), findsNothing);
      expect(find.text('Last 30 days'), findsNothing);
      expect(find.text('Last 24 hours'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('failure and empty messages use the selected locale', (
    tester,
  ) async {
    await tester.pumpWidget(
      chart((_) async => null, locale: const Locale('tr')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sunucu geçmişi yüklenemedi.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      chart((_) async => history(), locale: const Locale('tr')),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Grafik çizmek için henüz yeterli geçmiş yok.'),
      findsOneWidget,
    );
  });

  testWidgets('recent samples are used when daily samples are insufficient', (
    tester,
  ) async {
    await tester.pumpWidget(
      chart((_) async => history(daily: [1], recent: [2, 3])),
    );
    await tester.pumpAndSettle();
    expect(find.text('Last 24 hours'), findsOneWidget);
    expect(find.text('Last 30 days'), findsNothing);
  });

  testWidgets('changing server reloads its history', (tester) async {
    final ids = <String>[];
    Future<TrackerHistory?> load(String id) async {
      ids.add(id);
      return id == 'a' ? null : history(recent: [1, 2]);
    }

    await tester.pumpWidget(chart(load));
    await tester.pumpAndSettle();
    expect(find.text('Try again'), findsOneWidget);
    await tester.pumpWidget(chart(load, id: 'b'));
    await tester.pumpAndSettle();
    expect(ids, ['a', 'b']);
    expect(find.text('Last 24 hours'), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
  });
}
