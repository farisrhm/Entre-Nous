import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:jusqua_nous/app/theme.dart';
import 'package:jusqua_nous/core/application/providers.dart';
import 'package:jusqua_nous/core/data/supabase_wedding_repository.dart';
import 'package:jusqua_nous/features/moments/domain/moment.dart';
import 'package:jusqua_nous/features/moments/presentation/moments_page.dart';
import 'package:jusqua_nous/features/story/film/memory_film_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const uid = 'b52d499a-f6a9-4772-ad91-149d853e36e5';
const other = '86828ab6-34fb-4956-b54c-607d945cb445';
String ref(String user, int n) =>
    'storage:wedding-photos/$user/${'$n' * 32}.jpeg';

/// In-memory server: real client and repository, only HTTP is replaced.
class Server {
  List<Map<String, dynamic>> moments = [];
  final uploads = <String>[];
  final sent = <Map<String, dynamic>>[];
  bool missing = false, offline = false, sendFails = false, closed = false;
  late final Uint8List photo;

  http.Response json(Object? body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  Future<http.Response> handle(http.Request request) async {
    final r = _respond(request);
    return http.Response.bytes(
      r.bodyBytes,
      r.statusCode,
      headers: r.headers,
      request: request,
    );
  }

  http.Response _respond(http.Request request) {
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
          {'id': uid, 'name': 'Faris'},
          {'id': other, 'name': 'Alyssa'},
        ],
        'entries': [],
      });
    }
    if (offline) return json({'message': 'down'}, 500);
    if (path == '/rest/v1/rpc/list_moments') {
      return missing
          ? json({'code': 'PGRST202', 'message': 'missing'}, 404)
          : json(moments);
    }
    if (path == '/rest/v1/rpc/send_moment') {
      if (sendFails) return json({'message': 'down'}, 500);
      if (closed) {
        return json({
          'code': 'P0001',
          'message': 'Cet instant est terminé',
        }, 400);
      }
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      sent.add(body);
      moments[0] = {
        ...moments[0],
        'mine': body['p_photo'],
        if (moments[0]['partner_sent'] == true) 'theirs': ref(other, 2),
      };
      return http.Response('', 204);
    }
    if (path.startsWith('/storage/v1/object/')) {
      if (request.method == 'GET') return http.Response.bytes(photo, 200);
      uploads.add(path);
      return json({'Key': path, 'Id': 'id'});
    }
    return json({}, 404);
  }
}

Map<String, dynamic> row(
  String day, {
  String? mine,
  String? theirs,
  bool? sent,
}) => {
  'day': day,
  'opens_at': '${day}T12:00:00Z',
  'mine': mine,
  'theirs': theirs,
  'partner_sent': sent ?? theirs != null,
};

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
  late Server server;
  var shots = 0;
  Object? cameraError;

  setUp(() {
    server = Server();
    shots = 0;
    cameraError = null;
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 15)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> mount(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    late SupabaseWeddingRepository repository;
    // Real timers and isolates: outside the widget test's fake clock.
    await tester.runAsync(() async {
      server.photo = (await rootBundle.load(
        'assets/images/home_1.jpg',
      )).buffer.asUint8List();
      final client = SupabaseClient(
        'https://test.supabase.co',
        'public',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient(server.handle),
      );
      repository = SupabaseWeddingRepository(client);
      await repository.login('person@example.com', 'password');
    });
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          preferencesProvider.overrideWithValue(prefs),
          repositoryProvider.overrideWithValue(repository),
          momentCameraProvider.overrideWithValue(() async {
            shots++;
            if (cameraError != null) throw cameraError!;
            return server.photo;
          }),
        ],
        child: RepaintBoundary(
          key: boundary,
          child: MaterialApp.router(
            debugShowCheckedModeBanner: false,
            theme: weddingTheme(),
            locale: const Locale('fr'),
            supportedLocales: const [Locale('fr')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            routerConfig: GoRouter(
              initialLocation: '/universe/moments',
              routes: [
                GoRoute(
                  path: '/universe',
                  builder: (_, _) => const Text('Univers'),
                ),
                GoRoute(
                  path: '/universe/moments',
                  builder: (_, _) => const MomentsPage(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> capture(WidgetTester tester, String name) => tester.runAsync(
    () async {
      final render =
          boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await render.toImage();
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      await File(
        '/tmp/moments-$name.png',
      ).writeAsBytes(png!.buffer.asUint8List());
      image.dispose();
    },
  );

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.tap(find.text(label));
    await settle(tester);
  }

  /// Stops the page's periodic refresh before the test ends.
  Future<void> close(WidgetTester tester) =>
      tester.pumpWidget(const SizedBox());

  test('a film keeps revealed days only, in order, two photos a day', () {
    final moments = [
      Moment.fromJson(row('2027-01-02', mine: 'c', theirs: 'd')),
      Moment.fromJson(row('2027-01-01', mine: 'x')),
      Moment.fromJson(row('2026-12-31', mine: 'a', theirs: 'b')),
    ];
    expect(Moment.filmPhotos(moments), ['a', 'b', 'c', 'd']);
  });

  testWidgets('before the first signal and before the migration', (
    tester,
  ) async {
    server.missing = true;
    await mount(tester);
    expect(find.textContaining('ouvrira très bientôt'), findsOneWidget);
    server.missing = false;
    await tester.pump(const Duration(seconds: 21));
    await settle(tester);
    expect(find.textContaining('premier instant approche'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await settle(tester);
    expect(find.text('Univers'), findsOneWidget);
    await close(tester);
  });

  testWidgets('take, retake, send once despite a failure, then reveal', (
    tester,
  ) async {
    server.moments = [row('2026-12-29', sent: true)];
    await mount(tester);
    expect(find.textContaining('La photo d’Alyssa'), findsOneWidget);
    await capture(tester, 'waiting');
    await tap(tester, 'Prendre ma photo');
    await tap(tester, 'Reprendre');
    expect(shots, 2);
    server.sendFails = true;
    await tap(tester, 'Envoyer');
    expect(find.textContaining('n’est pas partie'), findsOneWidget);
    expect(server.uploads, hasLength(2)); // original and thumbnail
    server.sendFails = false;
    await tap(tester, 'Envoyer');
    expect(server.uploads, hasLength(2));
    expect(server.sent.single['p_day'], '2026-12-29');
    expect(
      server.sent.single['p_photo'],
      startsWith('storage:wedding-photos/$uid/'),
    );
    expect(find.text('Envoyer'), findsNothing);
    expect(find.text('Alyssa'), findsOneWidget);
    expect(find.textContaining('dès son envoi'), findsNothing);
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('waits for the partner, then refreshes by itself', (
    tester,
  ) async {
    server.moments = [row('2026-12-29', mine: ref(uid, 1))];
    await mount(tester);
    expect(find.textContaining('dès son envoi'), findsOneWidget);
    server.moments = [
      row('2026-12-29', mine: ref(uid, 1), theirs: ref(other, 2)),
    ];
    // An outage keeps the page on screen.
    server.offline = true;
    await tester.pump(const Duration(seconds: 21));
    await settle(tester);
    expect(find.textContaining('dès son envoi'), findsOneWidget);
    server.offline = false;
    await tester.pump(const Duration(seconds: 21));
    await settle(tester);
    expect(find.textContaining('dès son envoi'), findsNothing);
    await close(tester);
  });

  testWidgets('a closed moment and a refused camera are explained', (
    tester,
  ) async {
    server.moments = [row('2026-12-29')];
    await mount(tester);
    cameraError = PlatformException(code: 'camera_access_denied');
    await tap(tester, 'Prendre ma photo');
    expect(find.textContaining('Autorise l’appareil photo'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await settle(tester);
    cameraError = null;
    await tap(tester, 'Prendre ma photo');
    server.closed = true;
    server.moments = [row('2026-12-30'), row('2026-12-29')];
    await tap(tester, 'Envoyer');
    expect(find.textContaining('le suivant a commencé'), findsOneWidget);
    expect(find.text('Prendre ma photo'), findsOneWidget);
    await close(tester);
  });

  testWidgets('history by month opens the film in pairs', (tester) async {
    server.moments = [
      row('2027-01-02', mine: ref(uid, 1), theirs: ref(other, 2)),
      row('2027-01-01', mine: ref(uid, 3), theirs: ref(other, 4)),
      row('2026-12-31', mine: ref(uid, 5)),
      row('2026-12-30', sent: true),
      row('2026-12-29', mine: ref(uid, 6), theirs: ref(other, 7)),
    ];
    await mount(tester);
    expect(find.text('Le film de janvier'), findsOneWidget);
    expect(find.text('Le film de décembre'), findsNothing);
    expect(find.text('Instant manqué'), findsOneWidget);
    expect(find.text('vendredi 1er janvier'), findsOneWidget);
    expect(find.text('mercredi 30 décembre'), findsNothing);
    expect(tester.takeException(), isNull);
    await capture(tester, 'history');
    await tap(tester, 'Tous nos instants');
    await tester.pump(const Duration(seconds: 1));
    final page = tester.widget<MemoryFilmPage>(find.byType(MemoryFilmPage));
    expect((page.pairs, page.scenes), (true, 3));
    expect(page.photos.first, ref(uid, 6));
    await close(tester);
  });
}
