import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jusqua_nous/app/theme.dart';
import 'package:jusqua_nous/core/application/providers.dart';
import 'package:jusqua_nous/core/data/local_wedding_repository.dart';
import 'package:jusqua_nous/features/surprises/data/sweet_word_player.dart';
import 'package:jusqua_nous/features/surprises/domain/sweet_words.dart';
import 'package:jusqua_nous/features/surprises/presentation/surprises_page.dart';
import 'package:jusqua_nous/features/surprises/presentation/sweet_words_sheet.dart';

class FakeWordPlayer implements SweetWordPlayer {
  final calls = <String>[];
  Completer<void>? completion;
  int stops = 0;
  bool disposed = false;
  @override
  Future<void> play(String asset) {
    calls.add(asset);
    completion = Completer<void>();
    return completion!.future;
  }

  void finish() {
    if (completion != null && !completion!.isCompleted) completion!.complete();
  }

  @override
  Future<void> stop() async {
    stops++;
    finish();
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    await stop();
  }
}

void main() {
  final words = SweetWords.catalog.take(3).toList();
  final button = find.byKey(const ValueKey('sweet-word-button'));

  test('Only exact existing recording paths enter the catalog', () {
    expect(SweetWords.available([]), isEmpty);
    expect(
      SweetWords.available([
        words[0].asset,
        words[2].asset,
        'assets/audio/mots_doux/README.md',
        'assets/audio/mots_doux/missing.m4a',
      ]).map((w) => w.asset),
      [words[0].asset, words[2].asset],
    );
  });

  test('Every cycle is complete, without immediate cross-cycle repeats', () {
    for (var seed = 0; seed < 100; seed++) {
      final draw = SweetWordDraw(words, random: Random(seed));
      String? last;
      for (var cycle = 0; cycle < 20; cycle++) {
        final heard = <String>{};
        for (var i = 0; i < words.length; i++) {
          final next = draw.next()!.asset;
          expect(next, isNot(last));
          expect(heard.add(next), isTrue);
          last = next;
        }
        expect(heard, words.map((w) => w.asset).toSet());
      }
    }
  });

  test('Zero, one, duplicate and failed recordings remain safe', () {
    expect(SweetWordDraw([]).next(), isNull);
    final single = SweetWordDraw([words.first, words.first]);
    for (var i = 0; i < 10; i++) {
      expect(single.next(), words.first);
    }
    single.exclude(words.first.asset);
    expect(single.next(), isNull);
    final draw = SweetWordDraw(words, random: Random(4));
    draw.next();
    draw.exclude(words[1].asset);
    for (var i = 0; i < 12; i++) {
      expect(draw.next()!.asset, isNot(words[1].asset));
    }
  });

  testWidgets(
    'Real bundled manifest discovers exactly the eight supplied voices',
    (tester) async {
      final available = await loadAvailableSweetWords();
      expect(available.map((word) => word.asset.split('/').last).toSet(), {
        'te_extrano.m4a',
        'tu_me_manques.m4a',
        'te_quiero.m4a',
        'mi_amor.m4a',
        'ma_princesse.m4a',
        'ma_future_femme.m4a',
        'je_pense_a_toi.m4a',
        'un_beso.m4a',
      });
    },
  );

  Future<FakeWordPlayer> mount(
    WidgetTester tester, {
    List<SweetWord>? recordings,
    double textScale = 1,
    bool reduceMotion = true,
    Future<List<SweetWord>> Function()? loader,
  }) async {
    final player = FakeWordPlayer();
    await tester.pumpWidget(
      MaterialApp(
        theme: weddingTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: SweetWordsSheet(
            loadWords: loader ?? () async => recordings ?? words,
            player: player,
            random: Random(2),
            reduceMotion: reduceMotion,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return player;
  }

  testWidgets('One button, no spoilers, no autoplay, no overlapping presses', (
    tester,
  ) async {
    final player = await mount(tester);
    expect(find.byType(FilledButton), findsOneWidget);
    expect(find.byType(TextButton), findsNothing);
    expect(find.byType(IconButton), findsNothing);
    expect(player.calls, isEmpty);
    for (final word in words) {
      expect(find.text(word.text), findsNothing);
    }
    await tester.tap(button);
    await tester.pump();
    expect(player.calls, hasLength(1));
    expect(
      find.text(words.firstWhere((w) => w.asset == player.calls.single).text),
      findsOneWidget,
    );
    await tester.tap(button);
    await tester.pump();
    expect(player.calls, hasLength(1));
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    player.finish();
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
    await tester.tap(button);
    await tester.pump();
    expect(player.calls, hasLength(2));
    expect(player.calls[0], isNot(player.calls[1]));
    player.finish();
    await tester.pumpAndSettle();
  });

  testWidgets('No files never calls the player or shows missing phrases', (
    tester,
  ) async {
    final player = await mount(tester, recordings: []);
    expect(find.textContaining('se préparent encore'), findsOneWidget);
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    await tester.tap(button);
    expect(player.calls, isEmpty);
    for (final word in SweetWords.catalog) {
      expect(find.text(word.text), findsNothing);
    }
  });

  testWidgets('Playback errors release the button and skip the bad recording', (
    tester,
  ) async {
    final player = await mount(tester);
    await tester.tap(button);
    await tester.pump();
    player.completion!.completeError(StateError('Cannot decode'));
    await tester.pumpAndSettle();
    expect(find.textContaining('n’a pas pu être lu'), findsOneWidget);
    expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
    final failed = player.calls.first;
    for (var i = 0; i < 4; i++) {
      await tester.tap(button);
      await tester.pump();
      expect(player.calls.last, isNot(failed));
      player.finish();
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('The same button retries a manifest error', (tester) async {
    var loads = 0;
    final player = await mount(
      tester,
      loader: () async {
        if (++loads == 1) throw StateError('Manifest unavailable');
        return words;
      },
    );
    expect(find.textContaining('Appuie à nouveau'), findsOneWidget);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(loads, 2);
    expect(player.calls, isEmpty);
    await tester.tap(button);
    await tester.pump();
    expect(player.calls, hasLength(1));
    player.finish();
    await tester.pumpAndSettle();
  });

  testWidgets('Leaving the app or closing the box stops the voice', (
    tester,
  ) async {
    final player = await mount(tester, reduceMotion: false);
    await tester.tap(button);
    await tester.pump(const Duration(milliseconds: 100));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(player.stops, greaterThan(0));
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(player.calls, hasLength(1), reason: 'No autoplay when returning');
    await tester.tap(button);
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(player.disposed, isTrue);
    expect(tester.takeException(), isNull);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('Small iPhone at text scale $scale has no overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final player = await mount(
        tester,
        textScale: scale,
        recordings: [SweetWords.catalog[8]],
      );
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Ma future femme'), findsOneWidget);
      expect(find.byType(FilledButton), findsOneWidget);
      player.finish();
      await tester.pumpAndSettle();
    });
  }

  Future<void> calendar(WidgetTester tester, String date) async {
    SharedPreferences.setMockInitialValues({'demo': false});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          preferencesProvider.overrideWithValue(prefs),
          repositoryProvider.overrideWithValue(LocalWeddingRepository(prefs)),
          clockProvider.overrideWith(
            (ref) => Stream.value(DateTime.parse(date)),
          ),
        ],
        child: MaterialApp(
          theme: weddingTheme(),
          home: const Scaffold(body: SurprisesPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('03'));
    await tester.tap(find.text('03'));
    await tester.pumpAndSettle();
  }

  testWidgets('J3 stays locked until 27 December Paris midnight', (
    tester,
  ) async {
    await calendar(tester, '2026-12-26T22:59:59Z');
    expect(find.byType(SweetWordsSheet), findsNothing);
  });
  for (final date in ['2026-12-26T23:00:00Z', '2027-01-03T12:00:00Z']) {
    testWidgets('J3 opens the box at $date', (tester) async {
      await calendar(tester, date);
      expect(find.byType(SweetWordsSheet), findsOneWidget);
      expect(find.text('Des mots, rien que pour toi'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
