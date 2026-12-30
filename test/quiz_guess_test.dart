import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jusqua_nous/app/theme.dart';
import 'package:jusqua_nous/features/daily_quiz/domain/daily_quiz.dart';
import 'package:jusqua_nous/features/daily_quiz/presentation/quiz_reveal.dart';

Map<String, dynamic> question(
  String kind,
  String prompt,
  List<String> options, [
  Map<String, dynamic> more = const {},
]) => {
  'id': prompt,
  'kind': kind,
  'prompt': prompt,
  'options': options,
  ...more,
};

DailyQuiz quiz() => DailyQuiz.fromJson({
  'day': '2027-01-02',
  'today': '2027-01-02',
  'quiz_id': 'v2-03',
  'title': 'Dodo',
  'submitted': true,
  'revealed': true,
  'version': 1,
  'own_answers': [0, 1, 0, 1, 2],
  'points': [true, false, true, false, true],
  'score': 3,
  'duel': {
    'points': {'a': 1, 'b': 4},
    'guesses': 8,
    'streak': 3,
  },
  'participants': [
    {
      'id': 'a',
      'name': 'Faris',
      'progress': 5,
      'submitted': true,
      'answers': [0, 1, 0, 1, 2],
    },
    {
      'id': 'b',
      'name': 'Alyssa',
      'progress': 5,
      'submitted': true,
      'answers': [0, 2, 0, 3, 0],
    },
  ],
  'questions': [
    question(
      'about',
      'Ta position officielle pour dormir ?',
      ['En étoile', 'En boule', 'Sur le ventre', 'Collé-serré'],
      {'subject': 'a'},
    ),
    question(
      'about',
      'Le réveil sonne. Première réaction chez Alyssa ?',
      ['Debout direct', 'Encore cinq minutes', 'Téléphone', 'Négociation'],
      {'subject': 'b'},
    ),
    question('who', 'Qui ronfle ?', ['Faris', 'Alyssa', 'Les deux', 'Aucun']),
    question('choice', 'On ouvre…', ['Un café', 'Un cinéma', 'Un spa', 'Rien']),
    question(
      'trivia',
      'Quel poisson a donné son nom aux Serranidae ?',
      ['Le saumon', 'La sardine', 'Le serran', 'Le clown'],
      {'correct': 2, 'explanation': 'Le serran, évidemment.'},
    ),
  ],
});

void main() {
  setUpAll(() async {
    await (FontLoader(
      'Cormorant Garamond',
    )..addFont(rootBundle.load('assets/fonts/CormorantGaramond.ttf'))).load();
    await (FontLoader(
      'DM Sans',
    )..addFont(rootBundle.load('assets/fonts/DMSans.ttf'))).load();
  });
  Future<void> show(
    WidgetTester tester,
    Widget child, {
    Size size = const Size(390, 844),
    double scale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: weddingTheme(),
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(scale),
          ),
          child: RepaintBoundary(
            key: const ValueKey('capture'),
            child: Scaffold(
              body: ListView(
                padding: const EdgeInsets.all(24),
                children: [child],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> capture(WidgetTester tester, String name) =>
      tester.runAsync(() async {
        final dir = Platform.environment['QUIZ_CAPTURES'];
        if (dir == null) return;
        final image = await tester
            .renderObject<RenderRepaintBoundary>(
              find.byKey(const ValueKey('capture')),
            )
            .toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$dir/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
        image.dispose();
      });

  testWidgets('les réponses se dévoilent une par une, puis le score', (
    tester,
  ) async {
    var finished = 0;
    await show(
      tester,
      QuizReveal(
        quiz: quiz(),
        userId: 'a',
        reduceMotion: true,
        onFinished: () => finished++,
      ),
    );
    expect(find.text('Alyssa a vu juste · +1'), findsOneWidget);
    expect(find.text('Faris s’est fait avoir'), findsNothing);
    expect(find.text('3 sur 5'), findsNothing);
    for (var i = 0; i < 4; i++) {
      await tester.ensureVisible(find.text('Réponse suivante'));
      await tester.tap(find.text('Réponse suivante'));
      await tester.pumpAndSettle();
      if (i == 0) await capture(tester, 'reveal');
    }
    expect(find.text('Faris s’est fait avoir'), findsOneWidget);
    expect(finished, 0);
    await tester.ensureVisible(find.text('Voir notre score'));
    await tester.tap(find.text('Voir notre score'));
    await tester.pumpAndSettle();
    expect(find.text('3 sur 5'), findsOneWidget);
    expect(finished, 1);
    expect(tester.takeException(), null);
    await capture(tester, 'score');
  });

  testWidgets('une fois vu, tout reste ouvert, même en grand texte', (
    tester,
  ) async {
    await show(
      tester,
      QuizReveal(quiz: quiz(), userId: 'b', startOpen: true, onFinished: () {}),
      size: const Size(320, 640),
      scale: 1.8,
    );
    expect(find.text('3 sur 5'), findsOneWidget);
    expect(tester.takeException(), null);
  });

  testWidgets('chacun sait s’il répond pour lui ou s’il devine', (
    tester,
  ) async {
    final q = quiz();
    Widget role(String user, int i) => QuizRole(
      question: q.questions[i],
      people: q.participants,
      userId: user,
    );
    await show(
      tester,
      Column(
        children: [
          role('a', 0),
          role('b', 0),
          role('a', 4),
          const SizedBox(height: 24),
          QuizDuelCard(duel: q.duel!, people: q.participants),
        ],
      ),
    );
    expect(find.text('RÉPONDS POUR TOI'), findsOneWidget);
    expect(find.text('DEVINE FARIS'), findsOneWidget);
    expect(find.text('CULTURE'), findsOneWidget);
    expect(find.text('Alyssa mène. 3 jours d’affilée à deux.'), findsOneWidget);
    await capture(tester, 'duel');
  });
}
