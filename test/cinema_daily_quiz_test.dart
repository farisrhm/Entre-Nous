import 'dart:math';
import 'dart:ui' as ui;
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jusqua_nous/app/theme.dart';
import 'package:jusqua_nous/core/application/providers.dart';
import 'package:jusqua_nous/core/domain/wedding_repository.dart';
import 'package:jusqua_nous/core/domain/entry.dart';
import 'package:jusqua_nous/features/cinema/domain/cinema.dart';
import 'package:jusqua_nous/features/cinema/data/cinema_store.dart';
import 'package:jusqua_nous/features/cinema/presentation/cinema_page.dart';
import 'package:jusqua_nous/features/cinema/presentation/cinema_choices.dart';
import 'package:jusqua_nous/features/daily_quiz/domain/daily_quiz.dart';
import 'package:jusqua_nous/features/daily_quiz/data/daily_quiz_store.dart';
import 'package:jusqua_nous/features/daily_quiz/presentation/quiz_home.dart';
import 'package:jusqua_nous/features/daily_quiz/presentation/quiz_play.dart';

const movies = [
  CinemaMovie(
    id: 1,
    title: 'Une histoire à deux',
    year: '2024',
    runtime: 90,
    genres: ['Romance'],
    addedBy: 'a',
  ),
  CinemaMovie(
    id: 2,
    title: 'Étoiles lointaines',
    year: '2021',
    runtime: 145,
    genres: ['Aventure'],
    addedBy: 'b',
  ),
];

class FakeCinema extends CinemaStore {
  FakeCinema(SharedPreferences prefs) : super(prefs, null);
  @override
  Future<CinemaCollection> load() async =>
      const CinemaCollection(movies: movies);
  @override
  Future<void> refreshMetadata() async {}
}

class FakeRepo implements WeddingRepository {
  @override
  String? get userId => 'a';
  @override
  bool get isCloud => false;
  @override
  List<Member> get members => const [
    Member('a', 'Faris'),
    Member('b', 'Alyssa'),
  ];
  @override
  Future<List<Entry>> load() async => [];
  @override
  Future<void> save(Entry entry) async {}
  @override
  Future<void> delete(Entry entry) async {}
}

class FakeQuiz extends DailyQuizStore {
  FakeQuiz(SharedPreferences prefs) : super(prefs, null);
  @override
  String get userId => 'a';
  int version = 0;
  List<int?> answers = List.filled(5, null);
  bool submitted = false, fail = false, partnerDone = false;
  DailyQuiz snapshot() => DailyQuiz(
    day: '2026-12-18',
    today: '2026-12-18',
    title: 'Notre complicité',
    id: 'v1-01',
    version: version,
    answers: List.of(answers),
    submitted: submitted,
    revealed: submitted && partnerDone,
    questions: List.generate(
      5,
      (i) => DailyQuestion(
        id: 'q$i',
        prompt: 'Quel instant aimerais-tu partager avec moi ?',
        options: const [
          'Une promenade',
          'Un petit dîner',
          'Une nouvelle aventure',
          'Un moment calme',
        ],
      ),
    ),
    participants: [
      QuizParticipant(
        'a',
        'Faris',
        answers.where((a) => a != null).length,
        submitted,
        List.of(answers),
      ),
      QuizParticipant(
        'b',
        'Alyssa',
        partnerDone ? 5 : 0,
        partnerDone,
        submitted && partnerDone ? [0, 1, 2, 3, 0] : null,
      ),
    ],
  );
  @override
  Future<DailyQuiz> get([String? day]) async => snapshot();
  @override
  Future<DailyQuiz> save(
    String day,
    List<int?> values,
    int expected, {
    bool submit = false,
  }) async {
    if (fail) throw StateError('Offline');
    if (expected != version) throw StateError('Une progression plus récente');
    version++;
    answers = List.of(values);
    submitted = submit;
    return snapshot();
  }
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('fr');
    await (FontLoader(
      'Cormorant Garamond',
    )..addFont(rootBundle.load('assets/fonts/CormorantGaramond.ttf'))).load();
    await (FontLoader(
      'DM Sans',
    )..addFont(rootBundle.load('assets/fonts/DMSans.ttf'))).load();
  });
  test(
    'cinema filters accent, duration, seen status and surprise never returns watched',
    () {
      expect(const CinemaFilter(query: 'etoiles').apply(movies).single.id, 2);
      expect(const CinemaFilter(maxMinutes: 100).apply(movies).single.id, 1);
      expect(const CinemaFilter(genre: 'Romance').apply(movies).single.id, 1);
      final watched = CinemaMovie(
        id: 3,
        title: 'Vu',
        watchedAt: DateTime(2026),
      );
      for (var i = 0; i < 30; i++) {
        expect(surpriseMovie([...movies, watched], Random(i)).watched, false);
      }
      expect(() => surpriseMovie([watched], Random()), throwsStateError);
      final series = CinemaMovie.fromJson({
        'id': -1,
        'title': 'Une série',
        'runtime': 45,
        'seasons': 2,
        'episodes': 16,
      });
      expect(series.isSeries, true);
      expect(series.duration, contains('/ épisode'));
      expect(CinemaMovie.fromJson(series.toJson()).seasons, 2);
      expect(
        const CinemaFilter(series: true).apply([...movies, series]).single.id,
        -1,
      );
      expect(
        const CinemaFilter(series: false).apply([...movies, series]).length,
        2,
      );
    },
  );
  Future<SharedPreferences> setup(WidgetTester tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    return SharedPreferences.getInstance();
  }

  Widget app(
    SharedPreferences prefs,
    Widget child, {
    FakeQuiz? quiz,
    FakeCinema? cinema,
    double scale = 1,
  }) => ProviderScope(
    overrides: [
      preferencesProvider.overrideWithValue(prefs),
      repositoryProvider.overrideWithValue(FakeRepo()),
      if (quiz != null) dailyQuizStoreProvider.overrideWithValue(quiz),
      if (cinema != null) cinemaStoreProvider.overrideWithValue(cinema),
    ],
    child: MaterialApp(
      theme: weddingTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: true,
        ),
        child: child!,
      ),
      home: RepaintBoundary(key: const ValueKey('capture'), child: child),
    ),
  );
  Future<void> capture(WidgetTester tester, String file) async {
    await tester.runAsync(() async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('capture')),
      );
      final image = await boundary.toImage(pixelRatio: 1.5);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File(file).writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  testWidgets(
    'cinema immersive collection, filters and reduced-motion surprise',
    (tester) async {
      final prefs = await setup(tester);
      await tester.pumpWidget(
        app(prefs, const CinemaPage(), cinema: FakeCinema(prefs)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Notre cinéma'), findsOneWidget);
      expect(tester.takeException(), null);
      await capture(tester, '/tmp/cinema-preview.png');
      await tester.scrollUntilVisible(
        find.text('Retrouver une envie chez nous'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(find.byType(TextField), 'etoiles');
      await tester.pumpAndSettle();
      expect(tester.takeException(), null);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app(prefs, const CinemaSurprise(movies: movies)));
      await tester.pumpAndSettle();
      expect(find.text('Et si c’était celui-ci ?'), findsOneWidget);
      expect(find.text('Découvrir notre choix'), findsOneWidget);
      expect(tester.takeException(), null);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('quiz homepage and large-text cards fit small devices', (
    tester,
  ) async {
    final prefs = await setup(tester);
    final quiz = FakeQuiz(prefs);
    await tester.pumpWidget(app(prefs, const QuizHome(), quiz: quiz));
    await tester.pumpAndSettle();
    await capture(tester, '/tmp/quiz-preview.png');
    expect(find.text('Notre complicité'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    tester.view.physicalSize = const Size(320, 640);
    await tester.pumpWidget(
      app(prefs, const QuizPlay(day: '2026-12-18'), quiz: quiz, scale: 1.6),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), null);
    await tester.scrollUntilVisible(find.text('Un moment calme'), 180);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Un moment calme'));
    await tester.pumpAndSettle();
    expect(quiz.draft('2026-12-18')?['answers'][0] ?? quiz.answers[0], 3);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(quiz.answers[0], 3);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'quiz retains offline choices, retries and only reveals after partner completes',
    (tester) async {
      final prefs = await setup(tester);
      final quiz = FakeQuiz(prefs)..fail = true;
      await tester.pumpWidget(
        app(prefs, const QuizPlay(day: '2026-12-18'), quiz: quiz),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Une promenade'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(quiz.draft('2026-12-18')?['answers'][0], 0);
      await tester.pumpWidget(const SizedBox());
      quiz.fail = false;
      await tester.pumpWidget(
        app(prefs, const QuizPlay(day: '2026-12-18'), quiz: quiz),
      );
      await tester.pumpAndSettle();
      expect(quiz.answers[0], 0);
      for (var i = 0; i < 5; i++) {
        if (i > 0) {
          await tester.scrollUntilVisible(find.text('Une promenade'), -200);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Une promenade'));
          await tester.pumpAndSettle();
        }
        final label = i == 4 ? 'Garder mes cinq réponses' : 'La suite';
        await tester.scrollUntilVisible(find.text(label), 180);
        await tester.pumpAndSettle();
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }
      expect(quiz.submitted, true);
      expect(find.text('TON PETIT SECRET EST BIEN GARDÉ'), findsOneWidget);
      expect(find.text('Et toi, tu as choisi…'), findsNothing);
      quiz.partnerDone = true;
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('Et toi, tu as choisi…'), findsOneWidget);
      expect(tester.takeException(), null);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
