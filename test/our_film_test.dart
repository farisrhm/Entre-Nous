import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:jusqua_nous/app/theme.dart';
import 'package:jusqua_nous/features/our_film/domain/our_film.dart';
import 'package:jusqua_nous/features/our_film/presentation/our_film_page.dart';

void main() {
  testWidgets(
    'Opens only on request, prevents duplicate launches, handles failure',
    (tester) async {
      final pending = Completer<bool>();
      final calls = <Uri>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: weddingTheme(),
          home: OurFilmPage(
            openLink: (url) {
              calls.add(url);
              return pending.future;
            },
          ),
        ),
      );
      expect(calls, isEmpty);
      final button = find.text('Regarder notre film');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pump();
      expect(calls, [OurFilm.url]);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      pending.complete(false);
      await tester.pumpAndSettle();
      expect(find.textContaining('Impossible d’ouvrir'), findsOneWidget);
      expect(find.text('Réessayer'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Card navigates; detail has no empty bonus sections at large text size',
    (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const Scaffold(
              body: SingleChildScrollView(
                child: OurFilmCard(reduceMotion: true),
              ),
            ),
          ),
          GoRoute(
            path: '/our-film',
            builder: (_, _) => OurFilmPage(openLink: (_) async => true),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MaterialApp.router(
          theme: weddingTheme(),
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.7)),
            child: child!,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Découvrir notre film'));
      await tester.tap(find.text('Découvrir notre film'));
      await tester.pumpAndSettle();
      expect(find.text(OurFilm.authors), findsOneWidget);
      expect(find.text('Prolonger ce moment'), findsNothing);
      await tester.ensureVisible(find.text('Regarder notre film'));
      await tester.tap(find.text('Regarder notre film'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Impossible d’ouvrir'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('A platform exception is recoverable', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: OurFilmPage(
          openLink: (_) async => throw StateError('unavailable'),
        ),
      ),
    );
    await tester.ensureVisible(find.text('Regarder notre film'));
    await tester.tap(find.text('Regarder notre film'));
    await tester.pumpAndSettle();
    expect(find.text('Réessayer'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );
  });
}
