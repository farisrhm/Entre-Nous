import 'dart:ui' as ui;
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jusqua_nous/app/theme.dart';
import 'package:jusqua_nous/core/application/providers.dart';
import 'package:jusqua_nous/core/data/local_wedding_repository.dart';
import 'package:jusqua_nous/features/signs/data/sign_store.dart';
import 'package:jusqua_nous/features/signs/domain/little_sign.dart';
import 'package:jusqua_nous/features/signs/presentation/sign_editor.dart';
import 'package:jusqua_nous/features/signs/presentation/signs_page.dart';
import 'package:jusqua_nous/features/signs/presentation/sign_paper.dart';

class FailingStore extends SignStore {
  FailingStore(SharedPreferences prefs) : super(prefs, null);
  int attempts = 0;
  @override
  Future<void> send(
    String id,
    SignGesture gesture, {
    bool reply = false,
  }) async {
    attempts++;
    throw StateError('offline');
  }
}

void main() {
  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets('draw, ignore second finger, undo and preview on $platform', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      tester.view.physicalSize = const Size(320, 812);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = SignStore(prefs, null);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            preferencesProvider.overrideWithValue(prefs),
            signStoreProvider.overrideWithValue(store),
            repositoryProvider.overrideWithValue(LocalWeddingRepository(prefs)),
          ],
          child: MaterialApp(theme: weddingTheme(), home: const SignEditor()),
        ),
      );
      await tester.pumpAndSettle();
      final paper = find.byType(SignPaper);
      final rect = tester.getRect(paper);
      final finger = await tester.startGesture(
        rect.center - const Offset(40, 0),
        pointer: 1,
      );
      await tester.pump(const Duration(milliseconds: 100));
      await finger.moveBy(const Offset(20, -30));
      final second = await tester.startGesture(
        rect.center + const Offset(40, 0),
        pointer: 2,
      );
      await second.moveBy(const Offset(0, 20));
      await second.up();
      await tester.pump(const Duration(milliseconds: 250));
      await finger.moveBy(const Offset(40, 40));
      await finger.up();
      await tester.pumpAndSettle();
      var g = SignGesture.fromJson(
        Map<String, dynamic>.from(store.draft(null)!['gesture']),
      );
      expect(g.strokes.length, 1);
      expect(g.pointCount, greaterThan(2));
      await tester.tap(find.text('Prévisualiser'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.widget<SignPaper>(paper).playhead, isNotNull);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Revenir au dessin'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Annuler le dernier trait'));
      await tester.pumpAndSettle();
      expect(
        SignGesture.fromJson(
          Map<String, dynamic>.from(store.draft(null)!['gesture']),
        ).isEmpty,
        true,
      );
      expect(tester.takeException(), null);
      await tester.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    });
  }
  testWidgets(
    'failed send retains exact sealed draft and retries; large text fits',
    (tester) async {
      tester.view.physicalSize = const Size(320, 812);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({'reduceMotion': true});
      final prefs = await SharedPreferences.getInstance();
      final store = FailingStore(prefs);
      const g = SignGesture([
        [SignPoint(.2, .2, 0), SignPoint(.8, .8, 1000)],
      ]);
      await store.saveDraft(null, newSignId(), g);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            preferencesProvider.overrideWithValue(prefs),
            signStoreProvider.overrideWithValue(store),
          ],
          child: MaterialApp(
            theme: weddingTheme(),
            builder: (c, child) => MediaQuery(
              data: MediaQuery.of(
                c,
              ).copyWith(textScaler: const TextScaler.linear(1.7)),
              child: child!,
            ),
            home: const SignEditor(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Lui confier mon signe'));
      await tester.tap(find.text('Lui confier mon signe'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('L’envoi n’a pas pu être confirmé'),
        findsOneWidget,
      );
      expect(store.draft(null)!['pending'], true);
      expect(store.draft(null)!['gesture'], g.toJson());
      await tester.ensureVisible(find.text('Réessayer l’envoi'));
      await tester.tap(find.text('Réessayer l’envoi'));
      await tester.pumpAndSettle();
      expect(store.attempts, 2);
      expect(tester.takeException(), null);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('render paper and reply with real fonts', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final f in {
      'Cormorant Garamond': 'CormorantGaramond',
      'DM Sans': 'DMSans',
    }.entries) {
      await (FontLoader(
        f.key,
      )..addFont(rootBundle.load('assets/fonts/${f.value}.ttf'))).load();
    }
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    SharedPreferences.setMockInitialValues({'reduceMotion': true});
    final prefs = await SharedPreferences.getInstance();
    final store = SignStore(prefs, null);
    final first = SignGesture([
      [
        const SignPoint(.5, .67, 0),
        const SignPoint(.24, .44, 300),
        const SignPoint(.22, .32, 500),
        const SignPoint(.3, .25, 800),
        const SignPoint(.4, .25, 1000),
        const SignPoint(.5, .35, 1200),
        const SignPoint(.6, .25, 1500),
        const SignPoint(.7, .25, 1800),
        const SignPoint(.78, .32, 2000),
        const SignPoint(.76, .44, 2300),
        const SignPoint(.5, .67, 2600),
      ],
    ]);
    final original = LittleSign(
      id: newSignId(),
      sender: 'partner',
      recipient: 'local',
      gesture: first,
      created: DateTime.now(),
    );
    await store.saveDraft(
      original.id,
      original.id,
      const SignGesture([
        [
          SignPoint(.4, .75, 0),
          SignPoint(.5, .79, 400),
          SignPoint(.65, .72, 800),
        ],
      ]),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          preferencesProvider.overrideWithValue(prefs),
          signStoreProvider.overrideWithValue(store),
        ],
        child: MaterialApp(
          theme: weddingTheme(),
          home: RepaintBoundary(
            key: const ValueKey('capture'),
            child: SignEditor(original: original),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), null);
    if (const bool.fromEnvironment('SIGN_PREVIEW')) {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('capture')),
      );
      await tester.runAsync(() async {
        final img = await boundary.toImage(pixelRatio: 2);
        final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
        await File(
          '/tmp/little-sign-preview.png',
        ).writeAsBytes(bytes!.buffer.asUint8List());
        img.dispose();
      });
    }
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('detail replay and favorite controls fit large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'reduceMotion': true});
    final prefs = await SharedPreferences.getInstance();
    final store = SignStore(prefs, null);
    final id = newSignId();
    await store.send(
      id,
      const SignGesture([
        [SignPoint(.2, .2, 0), SignPoint(.8, .8, 1000)],
      ]),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          preferencesProvider.overrideWithValue(prefs),
          signStoreProvider.overrideWithValue(store),
          repositoryProvider.overrideWithValue(LocalWeddingRepository(prefs)),
        ],
        child: MaterialApp(
          theme: weddingTheme(),
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(
              c,
            ).copyWith(textScaler: const TextScaler.linear(1.7)),
            child: child!,
          ),
          home: SignDetailPage(id: id),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Garder'));
    await tester.tap(find.text('Garder'));
    await tester.pumpAndSettle();
    expect(await store.favoriteIds(), contains(id));
    expect(tester.takeException(), null);
    await tester.pumpWidget(const SizedBox());
  });
}
