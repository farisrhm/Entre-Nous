import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jusqua_nous/app/theme.dart';
import 'package:jusqua_nous/core/application/providers.dart';
import 'package:jusqua_nous/core/data/local_wedding_repository.dart';
import 'package:jusqua_nous/core/domain/entry.dart';
import 'package:jusqua_nous/features/story/presentation/story_page.dart';

void main() {
  testWidgets('Album paginates without losing memories and searches accents', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final memories = List.generate(
      25,
      (i) => Entry(
        id: 'm$i',
        kind: EntryKind.memory,
        fields: {
          'title': i == 24 ? 'Été à deux' : 'Souvenir $i',
          'date': i.isEven ? '28 mars 2026' : '14 mai 2025',
          'body': 'Notre histoire',
          'photos': <String>[],
        },
      ),
    );
    SharedPreferences.setMockInitialValues({
      LocalWeddingRepository.key: jsonEncode(
        memories.map((e) => e.toJson()).toList(),
      ),
      'reduceMotion': true,
    });
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          preferencesProvider.overrideWithValue(prefs),
          repositoryProvider.overrideWithValue(LocalWeddingRepository(prefs)),
        ],
        child: MaterialApp(
          theme: weddingTheme(),
          home: const Scaffold(body: StoryPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('25 souvenirs'), findsOneWidget);
    expect(find.text('Page 1 sur 3'), findsOneWidget);
    expect(find.byKey(const ValueKey('memory-cover-m0')), findsNothing);
    expect(find.byKey(const ValueKey('memory-cover-m24')), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Page suivante'));
    await tester.tap(find.byTooltip('Page suivante'));
    await tester.pumpAndSettle();
    expect(find.text('Page 2 sur 3'), findsOneWidget);
    expect(tester.takeException(), null);
    await tester.ensureVisible(find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'ete');
    await tester.pumpAndSettle();
    expect(find.text('1 souvenir'), findsOneWidget);
    expect(find.byKey(const ValueKey('memory-cover-m24')), findsOneWidget);
    await tester.tap(find.byTooltip('Effacer la recherche'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2025'));
    await tester.pumpAndSettle();
    expect(find.text('12 souvenirs · 2025'), findsOneWidget);
    expect((await LocalWeddingRepository(prefs).load()).length, 25);
    expect(tester.takeException(), null);
    await tester.pumpWidget(const SizedBox());
  });
}
