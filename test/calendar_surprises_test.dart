import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jusqua_nous/app/theme.dart';
import 'package:jusqua_nous/core/application/providers.dart';
import 'package:jusqua_nous/core/data/supabase_wedding_repository.dart';
import 'package:jusqua_nous/features/surprises/domain/calendar_surprise.dart';
import 'package:jusqua_nous/features/surprises/domain/second_surprise.dart';
import 'package:jusqua_nous/features/surprises/presentation/prepare_surprises_page.dart';
import 'package:jusqua_nous/features/surprises/presentation/surprises_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const uid = 'b52d499a-f6a9-4772-ad91-149d853e36e5';

/// In-memory server: real client and repository, only HTTP is replaced.
class Server {
  final String name;
  final rows = <int, Map<String, dynamic>>{};
  final calls = <(String, Map<String, dynamic>)>[];
  bool offline = false, missingTable = false;
  Server(this.name);

  http.Response json(Object? body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  Future<http.Response> handle(http.Request request) async {
    final response = await _respond(request);
    return http.Response.bytes(
      response.bodyBytes,
      response.statusCode,
      headers: response.headers,
      request: request,
    );
  }

  Future<http.Response> _respond(http.Request request) async {
    final path = request.url.path;
    if (path == '/auth/v1/token') {
      return json({
        'access_token': 'token',
        'refresh_token': 'refresh',
        'token_type': 'bearer',
        'expires_in': 3600,
        'user': {
          'id': uid,
          'aud': 'authenticated',
          'created_at': '2026-01-01T00:00:00Z',
          'app_metadata': {},
          'user_metadata': {},
        },
      });
    }
    if (path == '/functions/v1/wedding-list') {
      return json({
        'userId': uid,
        'members': [
          {'id': uid, 'name': name},
        ],
        'entries': [],
      });
    }
    if (offline) throw http.ClientException('offline');
    if (path == '/rest/v1/calendar_surprises') {
      if (missingTable) {
        return json({'code': 'PGRST205', 'message': 'missing'}, 404);
      }
      final day = request.url.queryParameters['day'];
      return json([
        for (final row in rows.entries)
          if (day == null || day == 'eq.${row.key}') row.value,
      ]);
    }
    if (path.startsWith('/rest/v1/rpc/')) {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      calls.add((path.split('/').last, body));
      return http.Response('', 204);
    }
    return json({}, 404);
  }
}

void main() {
  late SupabaseClient client;

  Future<void> mount(WidgetTester tester, Server server, Widget page) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    late SupabaseWeddingRepository repository;
    // Real timers and isolates: outside the widget test's fake clock.
    await tester.runAsync(() async {
      client = SupabaseClient(
        'https://test.supabase.co',
        'public',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient(server.handle),
      );
      repository = SupabaseWeddingRepository(client);
      await repository.login('person@example.com', 'password');
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          preferencesProvider.overrideWithValue(prefs),
          repositoryProvider.overrideWithValue(repository),
          clockProvider.overrideWith(
            (ref) => Stream.value(DateTime.parse('2026-12-29T12:00:00Z')),
          ),
        ],
        child: MaterialApp(
          theme: weddingTheme(),
          home: Scaffold(body: page),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> open(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.tap(find.text(label));
    await settle(tester);
  }

  Future<void> closeSheet(WidgetTester tester) async {
    await tester.ensureVisible(find.text('Refermer'));
    await tester.tap(find.text('Refermer'));
    await tester.pumpAndSettle();
  }

  Map<String, dynamic> row(int day, {String title = 'Venue d’ailleurs'}) =>
      CalendarSurprise(
        day: day,
        title: title,
        message: 'Un mot préparé à distance',
        link: 'https://surprise.netlify.app/',
        linkLabel: 'Ouvrir la porte',
      ).toJson();

  test('Envelope dates run from 25 December to 23 January', () {
    expect(CalendarSurprise.dateLabel(1), '25 décembre');
    expect(CalendarSurprise.dateLabel(7), '31 décembre');
    expect(CalendarSurprise.dateLabel(8), '1er janvier');
    expect(CalendarSurprise.dateLabel(30), '23 janvier');
  });

  testWidgets('Alyssa sees remote content, updates and built-in fallback', (
    tester,
  ) async {
    final server = Server('Alyssa');
    server.rows[4] = row(4);
    await mount(tester, server, const SurprisesPage());
    expect(find.text('Préparer les enveloppes'), findsNothing);

    await open(tester, '04');
    expect(find.text('Venue d’ailleurs'), findsOneWidget);
    expect(find.text('Ouvrir la porte'), findsOneWidget);
    await closeSheet(tester);

    // Changed on the server: the next opening shows it, with no new build.
    server.rows[4] = row(4, title: 'Nouvelle version');
    await open(tester, '04');
    expect(find.text('Nouvelle version'), findsOneWidget);
    await closeSheet(tester);

    await open(tester, '02');
    expect(find.text(SecondSurprise.title), findsOneWidget);
    await closeSheet(tester);

    server.rows[2] = row(2, title: 'Remplace J2');
    await open(tester, '02');
    expect(find.text('Remplace J2'), findsOneWidget);
    unawaited(client.dispose());
  });

  testWidgets('Offline uses the last version read, else asks to retry', (
    tester,
  ) async {
    final server = Server('Alyssa');
    server.rows[4] = row(4);
    await mount(tester, server, const SurprisesPage());
    await open(tester, '04');
    await closeSheet(tester);

    server.offline = true;
    await open(tester, '04');
    expect(find.text('Venue d’ailleurs'), findsOneWidget);
    await closeSheet(tester);
    await open(tester, '02');
    expect(find.text(SecondSurprise.title), findsOneWidget);
    await closeSheet(tester);
    await open(tester, '05');
    expect(find.textContaining('n’a pas pu être chargée'), findsOneWidget);
    expect(find.text('Surprise nº 5'), findsNothing);
    unawaited(client.dispose());
  });

  testWidgets('Before the migration, envelopes keep working', (tester) async {
    final server = Server('Alyssa')..missingTable = true;
    await mount(tester, server, const SurprisesPage());
    await open(tester, '05');
    expect(find.text('Surprise nº 5'), findsOneWidget);
    unawaited(client.dispose());
  });

  testWidgets('Preparation is hidden from Alyssa and offered to Faris', (
    tester,
  ) async {
    await mount(tester, Server('Alyssa'), const PrepareSurprisesPage());
    expect(find.text('Cet espace garde ses secrets.'), findsOneWidget);
    expect(find.byType(ListTile), findsNothing);
    unawaited(client.dispose());
    await tester.pumpWidget(const SizedBox());
    await mount(tester, Server('Faris'), const SurprisesPage());
    expect(find.text('Préparer les enveloppes'), findsOneWidget);
    unawaited(client.dispose());
  });

  testWidgets('Faris validates, saves and resets an envelope', (tester) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final server = Server('Faris');
    await mount(tester, server, const PrepareSurprisesPage());
    await settle(tester);
    await tester.tap(find.text('28 décembre'));
    await tester.pumpAndSettle();

    Finder field(String label) => find.widgetWithText(TextField, label);
    Future<void> save() async {
      await tester.tap(find.text('Enregistrer l’enveloppe'));
      await settle(tester);
    }

    await tester.enterText(field('Titre'), 'Le procès');
    await save();
    expect(find.textContaining('Ajoute un message'), findsOneWidget);
    await tester.enterText(field('Lien (facultatif)'), 'http://a.fr');
    await save();
    expect(server.calls, isEmpty);

    // Leaving with unsaved text asks first.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Quitter sans enregistrer ?'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();

    await tester.enterText(
      field('Lien (facultatif)'),
      'proces.netlify.app/faris',
    );
    server.rows[4] = row(4, title: 'Le procès');
    await save();
    await tester.pumpAndSettle();
    expect(server.calls.single.$1, 'save_calendar_surprise');
    expect(server.calls.single.$2, {
      'p_day': 4,
      'p_title': 'Le procès',
      'p_message': '',
      'p_link': 'https://proces.netlify.app/faris',
      'p_link_label': null,
      'p_photo': null,
    });
    await settle(tester);
    expect(find.text('Le procès'), findsOneWidget);

    await tester.tap(find.text('Le procès'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rétablir le contenu d’origine'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rétablir'));
    await settle(tester);
    expect(server.calls.last.$1, 'reset_calendar_surprise');
    expect(server.calls.last.$2, {'p_day': 4});
    unawaited(client.dispose());
  });
}
