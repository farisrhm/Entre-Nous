import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jusqua_nous/app/theme.dart';
import 'package:jusqua_nous/core/application/providers.dart';
import 'package:jusqua_nous/core/data/local_wedding_repository.dart';
import 'package:jusqua_nous/features/surprises/domain/first_surprise.dart';
import 'package:jusqua_nous/features/surprises/domain/second_surprise.dart';
import 'package:jusqua_nous/features/surprises/presentation/first_surprise_sheet.dart';
import 'package:jusqua_nous/features/surprises/presentation/surprises_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<void> mountPage(WidgetTester tester, String now) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('demo', false);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          preferencesProvider.overrideWithValue(prefs),
          repositoryProvider.overrideWithValue(LocalWeddingRepository(prefs)),
          clockProvider.overrideWith(
            (ref) => Stream.value(DateTime.parse(now)),
          ),
        ],
        child: MaterialApp(
          theme: weddingTheme(),
          home: const Scaffold(body: SurprisesPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('J2 opens the five seals from 26 December in Paris', (
    tester,
  ) async {
    await mountPage(tester, '2026-12-25T23:00:00Z');
    await tester.ensureVisible(find.text('02'));
    await tester.tap(find.text('02'));
    await tester.pumpAndSettle();
    expect(find.text(SecondSurprise.title), findsOneWidget);
    expect(find.text('Entrer dans le château'), findsOneWidget);
  });

  testWidgets('J2 stays locked before Paris midnight, J1 is unchanged', (
    tester,
  ) async {
    await mountPage(tester, '2026-12-25T22:59:59Z');
    await tester.ensureVisible(find.text('02'));
    await tester.tap(find.text('02'));
    await tester.pumpAndSettle();
    expect(find.text(SecondSurprise.title), findsNothing);
    await tester.tap(find.text('01'));
    await tester.pumpAndSettle();
    expect(find.text(FirstSurprise.title), findsOneWidget);
    expect(find.text('Découvrir ma lettre'), findsOneWidget);
  });

  testWidgets('Five seals link fits a small screen and opens on tap only', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final calls = <Uri>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: weddingTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.6)),
          child: child!,
        ),
        home: Scaffold(
          body: FirstSurpriseSheet.second(
            openLink: (url) async {
              calls.add(url);
              return calls.length > 1;
            },
          ),
        ),
      ),
    );
    final button = find.text('Entrer dans le château');
    await tester.ensureVisible(button);
    expect(calls, isEmpty);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.textContaining('Le château n’a pas pu'), findsOneWidget);
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(calls, [
      for (var i = 0; i < 2; i++)
        Uri.parse('https://j-29-alyssa-et-faris.netlify.app/'),
    ]);
    expect(find.textContaining('n’a pas pu'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
