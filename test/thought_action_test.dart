import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jusqua_nous/app/theme.dart';
import 'package:jusqua_nous/core/application/providers.dart';
import 'package:jusqua_nous/core/domain/entry.dart';
import 'package:jusqua_nous/core/domain/wedding_repository.dart';
import 'package:jusqua_nous/features/universe/presentation/thought_action.dart';
import 'package:jusqua_nous/features/universe/domain/thought_kind.dart';

class ThoughtsRepo implements WeddingRepository {
  @override
  bool get isCloud => true;
  @override
  String get userId => 'faris';
  @override
  List<Member> get members => const [
    Member('faris', 'Faris'),
    Member('alyssa', 'Alyssa'),
  ];
  final attempts = <Entry>[];
  Completer<void>? wait;
  bool fail = false;
  @override
  Future<List<Entry>> load() async => [];
  @override
  Future<void> delete(Entry e) async {}
  @override
  Future<void> save(Entry e) async {
    attempts.add(e);
    if (fail) throw StateError('Offline');
    await wait?.future;
  }
}

void main() {
  test('unknown and absent preferences preserve the original thought', () {
    expect(ThoughtKind.fromCode(null), ThoughtKind.thinking);
    expect(ThoughtKind.fromCode('old'), ThoughtKind.thinking);
  });
  Future<void> mount(
    WidgetTester tester,
    ThoughtsRepo repo,
    SharedPreferences prefs, {
    double scale = 1,
  }) async {
    tester.view.physicalSize = const Size(320, 812);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          preferencesProvider.overrideWithValue(prefs),
          repositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(
          theme: weddingTheme(),
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(
              c,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: const Scaffold(
            body: Center(
              child: Padding(
                padding: EdgeInsets.all(44),
                child: ThoughtAction(),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'selection does not send; restores choice and prevents duplicate taps',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final repo = ThoughtsRepo();
      await mount(tester, repo, prefs);
      await tester.tap(find.byTooltip('Choisir une attention'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('thought-choice-goodnight')),
        120,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('thought-choice-goodnight')));
      await tester.pumpAndSettle();
      expect(repo.attempts, isEmpty);
      expect(find.text('Bonne nuit  ♡'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await mount(tester, repo, prefs);
      expect(find.text('Bonne nuit  ♡'), findsOneWidget);
      repo.wait = Completer();
      await tester.tap(find.byKey(const ValueKey('send-thought')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('send-thought')));
      await tester.pump();
      expect(repo.attempts.length, 1);
      expect(repo.attempts.single.text('variant'), 'goodnight');
      repo.wait!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Bonne nuit'), findsOneWidget);
      expect(tester.takeException(), null);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'long press selects without sending, failure retries same id, large text fits',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final repo = ThoughtsRepo()..fail = true;
      await mount(tester, repo, prefs, scale: 1.6);
      await tester.longPress(find.byKey(const ValueKey('send-thought')));
      await tester.pumpAndSettle();
      expect(repo.attempts, isEmpty);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('thought-choice-reunion')),
        100,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('thought-choice-reunion')));
      await tester.pumpAndSettle();
      expect(repo.attempts, isEmpty);
      await tester.tap(find.byKey(const ValueKey('send-thought')));
      await tester.pumpAndSettle();
      expect(repo.attempts.length, 1);
      repo.fail = false;
      await tester.tap(find.byKey(const ValueKey('send-thought')));
      await tester.pumpAndSettle();
      expect(repo.attempts.length, 2);
      expect(repo.attempts[0].id, repo.attempts[1].id);
      expect(repo.attempts.last.text('variant'), 'reunion');
      expect(tester.takeException(), null);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
