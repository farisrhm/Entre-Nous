import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:jusqua_nous/app/app.dart';
import 'package:jusqua_nous/app/theme.dart';
import 'package:jusqua_nous/core/application/providers.dart';
import 'package:jusqua_nous/core/data/supabase_wedding_repository.dart';
import 'package:jusqua_nous/features/word_game/data/word_game_store.dart';
import 'package:jusqua_nous/features/word_game/domain/word_game.dart';
import 'package:jusqua_nous/features/word_game/presentation/daisy.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'support/word_game_server.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('fr');
    for (final (name, file) in [
      ('Cormorant Garamond', 'CormorantGaramond'),
      ('DM Sans', 'DMSans'),
    ]) {
      await (FontLoader(
        name,
      )..addFont(rootBundle.load('assets/fonts/$file.ttf'))).load();
    }
  });

  final boundary = GlobalKey();
  late WordGameServer server;
  late SharedPreferences prefs;
  setUp(() async {
    server = WordGameServer();
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Ouvre l’app à [path], comme le ferait une notification.
  Future<void> open(
    WidgetTester tester,
    String path, {
    Size size = const Size(390, 844),
    bool still = true,
    double scale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await prefs.setBool('reduceMotion', still);
    late SupabaseWeddingRepository repository;
    await tester.runAsync(() async {
      repository = SupabaseWeddingRepository(
        SupabaseClient(
          'https://test.supabase.co',
          'public',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
          httpClient: MockClient(server.handle),
        ),
      );
      await repository.login('person@example.com', 'password');
    });
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    late GoRouter router;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          preferencesProvider.overrideWithValue(prefs),
          repositoryProvider.overrideWithValue(repository),
        ],
        child: RepaintBoundary(
          key: boundary,
          child: Consumer(
            builder: (_, ref, _) {
              router = ref.watch(routerProvider);
              return MaterialApp.router(
                debugShowCheckedModeBanner: false,
                theme: weddingTheme(),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
                routerConfig: router,
              );
            },
          ),
        ),
      ),
    );
    router.go(path);
    await settle(tester);
  }

  Future<void> close(WidgetTester tester) =>
      tester.pumpWidget(const SizedBox());

  Future<void> capture(WidgetTester tester, String name) =>
      tester.runAsync(() async {
        final dir = Platform.environment['WORD_CAPTURES'];
        if (dir == null) return;
        final image =
            await (boundary.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary)
                .toImage();
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$dir/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
        image.dispose();
      });

  Future<void> letters(WidgetTester tester, String all) async {
    for (final l in all.split('')) {
      await tester.ensureVisible(find.bySemanticsLabel(l));
      await tester.tap(find.bySemanticsLabel(l));
      await settle(tester);
    }
  }

  test('accents, casse, ligatures et ponctuation', () {
    expect(foldWord('Été à Noël'), 'ETE A NOEL');
    expect(foldWord('ça, ñ ÿ Ï'), 'CA, N Y I');
    expect(spellWord('Cœur'), 'Coeur');
    expect(foldWord('cœur').length, 5);
    for (final c in ['é', 'Z', 'ç']) {
      expect(isLetter(c), isTrue);
    }
    for (final c in [' ', '-', '’', '!', '3']) {
      expect(isLetter(c), isFalse);
    }
  });

  test('mots acceptés ou expliqués', () {
    for (final ok in [
      'L’été à Saint-Malo !',
      "aujourd'hui",
      'Cœur',
      '23 janvier',
      'e\u0301te\u0301',
    ]) {
      expect(wordProblem(ok), isNull, reason: ok);
    }
    expect(wordProblem('a'), contains('deux lettres'));
    expect(wordProblem('12 !'), contains('deux lettres'));
    expect(wordProblem('toi ❤️'), contains('Seulement'));
    expect(wordProblem('حبيبي'), contains('Seulement'));
    expect(wordProblem('x' * 41), contains('court'));
    expect(wordProblem('Été', 'C’est l’ete !'), contains('mystère'));
    expect(wordProblem('Mer', 'Un souvenir de merveille'), isNull);
  });

  test('une lettre, son effet et les pétales restants', () {
    final g = WordGame.fromJson(
      server.game('Été', letters: 'EZ', mine: false).view(),
    );
    expect(g.word, isNull);
    expect(g.cells, ['É', null, 'é']);
    expect((g.found('E'), g.found('Z'), g.found('T')), (true, false, false));
    expect((g.mistakes, g.petals), (1, 6));
  });

  test('identifiants de partie valides et uniques', () {
    final ids = {for (var i = 0; i < 50; i++) WordGameStore.newId()};
    expect(ids, hasLength(50));
    expect(
      ids.every(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ).hasMatch,
      ),
      isTrue,
    );
  });

  testWidgets('deviner, se tromper, quitter, reprendre, gagner', (
    tester,
  ) async {
    final game = server.game('L’été', mine: false, hint: 'Bientôt');
    await open(tester, '/universe/word-game/${game.id}');
    expect(find.text('Indice : Bientôt'), findsOneWidget);
    expect(find.text('Sept pétales, sept chances.'), findsOneWidget);
    await letters(tester, 'EZ');
    expect(find.text('É'), findsNWidgets(2));
    expect(find.text('Je t’aime…'), findsOneWidget);
    await capture(tester, 'jeu');
    // Une lettre déjà essayée ne se rejoue pas.
    await tester.tap(find.bySemanticsLabel('Z, absente'));
    await settle(tester);
    expect(server.guesses, ['E', 'Z']);
    await close(tester);

    await open(tester, '/universe/word-game');
    expect(find.text('Il te reste 6 pétales.'), findsOneWidget);
    await capture(tester, 'accueil');
    await tester.tap(find.text('Reprendre ma partie'));
    await settle(tester);
    expect(find.bySemanticsLabel('E, trouvée'), findsOneWidget);
    await letters(tester, 'LT');
    expect(find.text('Trouvé, mon amour !'), findsOneWidget);
    expect(find.text('À mon tour de cacher un mot'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await capture(tester, 'victoire');
    await close(tester);
  });

  testWidgets('une lettre perdue en route se renvoie sans pénalité', (
    tester,
  ) async {
    final game = server.game('Mer', mine: false);
    await open(tester, '/universe/word-game/${game.id}');
    server.offline = true;
    await letters(tester, 'Z');
    expect(find.textContaining('Le Z n’est pas parti'), findsOneWidget);
    server.offline = false;
    await letters(tester, 'Z');
    expect(find.textContaining('n’est pas parti'), findsNothing);
    expect(game.letters, 'Z');
    await close(tester);
  });

  testWidgets('septième erreur : elle s’endort et le mot se dévoile', (
    tester,
  ) async {
    final game = server.game('Cœur', mine: false, letters: 'OZXWVKJ');
    expect(game.status, 'playing');
    await open(tester, '/universe/word-game/${game.id}', still: false);
    expect(find.textContaining('Plus qu’un pétale'), findsOneWidget);
    await letters(tester, 'Q');
    expect(find.text('Chut, elle dort…'), findsOneWidget);
    // L’animation se termine d’elle-même.
    await tester.pump(const Duration(seconds: 2));
    await capture(tester, 'defaite-milieu');
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 8),
    );
    expect(tester.hasRunningAnimations, isFalse);
    expect(find.bySemanticsLabel('Mot : C, o, e, u, r'), findsOneWidget);
    await capture(tester, 'defaite');
    await close(tester);
  });

  testWidgets(
    'la fin se joue une fois, et jamais si on réduit les animations',
    (tester) async {
      final game = server.game('Mer', mine: true, letters: 'MER');
      final path = '/universe/word-game/${game.id}';
      await open(tester, path, still: false);
      expect(find.text('Alyssa a trouvé ton mot !'), findsOneWidget);
      expect(tester.widget<Daisy>(find.byType(Daisy)).playEnd, isTrue);
      await close(tester);
      await open(tester, path, still: false);
      expect(tester.widget<Daisy>(find.byType(Daisy)).playEnd, isFalse);
      expect(tester.hasRunningAnimations, isFalse);
      await close(tester);
      await prefs.clear();
      await open(tester, path);
      expect(tester.hasRunningAnimations, isFalse);
      await close(tester);
    },
  );

  testWidgets('cacher un mot, malgré une coupure, sans doublon', (
    tester,
  ) async {
    await open(tester, '/universe/word-game');
    await tester.tap(find.text('Choisir mon mot'));
    await settle(tester);
    expect(find.text('Quel mot pour Alyssa ?'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'L’été à Saint-Malo');
    await tester.enterText(find.byType(TextField).last, 'La mer');
    await settle(tester);
    await capture(tester, 'ecrire');
    server.loseReply = true;
    await tester.ensureVisible(find.text('Envoyer le mot'));
    await tester.tap(find.text('Envoyer le mot'));
    await settle(tester);
    expect(find.textContaining('n’est pas parti'), findsOneWidget);
    await tester.ensureVisible(find.text('Envoyer le mot'));
    await tester.tap(find.text('Envoyer le mot'));
    await settle(tester);
    expect(server.games, hasLength(1));
    expect(find.textContaining('Ton mot est bien caché'), findsOneWidget);
    // L’auteur suit la partie sans clavier.
    expect(find.bySemanticsLabel('A'), findsNothing);
    server.games.single.letters = 'EZ';
    await tester.pump(const Duration(seconds: 11));
    await settle(tester);
    expect(find.text('ALYSSA A DÉJÀ ESSAYÉ'), findsOneWidget);
    await capture(tester, 'auteur');
    await tester.tap(find.byTooltip('Retour à nos mots'));
    await settle(tester);
    expect(find.text('Choisir mon mot'), findsNothing);
    expect(find.text('« L’été à Saint-Malo »'), findsOneWidget);
    await close(tester);
  });

  testWidgets('petit écran, grand texte, long mot, et avant la mise à jour', (
    tester,
  ) async {
    final game = server.game(
      'Anticonstitutionnellement, mon amour !',
      mine: false,
      hint: 'Le plus long des mots pour la plus belle des personnes',
    );
    const small = Size(320, 568);
    await open(
      tester,
      '/universe/word-game/${game.id}',
      size: small,
      scale: 1.8,
    );
    expect(tester.takeException(), isNull);
    await close(tester);
    await open(tester, '/universe/word-game', size: small, scale: 1.8);
    expect(tester.takeException(), isNull);
    await close(tester);
    server.missing = true;
    await open(tester, '/universe/word-game');
    expect(find.textContaining('ouvrira très bientôt'), findsOneWidget);
    await close(tester);
  });
}
