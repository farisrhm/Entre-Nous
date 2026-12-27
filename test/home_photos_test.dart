import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jusqua_nous/app/theme.dart';
import 'package:jusqua_nous/core/application/providers.dart';
import 'package:jusqua_nous/core/data/supabase_wedding_repository.dart';
import 'package:jusqua_nous/core/widgets/shared.dart';
import 'package:jusqua_nous/features/home/data/home_photos.dart';
import 'package:jusqua_nous/features/home/presentation/home_photo.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const uid = 'b52d499a-f6a9-4772-ad91-149d853e36e5';
const daily = 'asset:assets/images/bottom_1.jpg';
final png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);
String photo(int n) => 'storage:wedding-photos/$uid/${'$n' * 32}.png';

/// In-memory server: real client and repository, only HTTP is replaced.
class Server {
  final photos = <String, String>{};
  int downloads = 0;
  bool offline = false, migrated = true;

  Future<http.Response> handle(http.Request request) async {
    http.Response json(Object? body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
      request: request,
    );
    final path = request.url.path;
    if (offline) throw http.ClientException('offline');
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
      return json({'userId': uid, 'members': [], 'entries': []});
    }
    if (path == '/rest/v1/home_photos') {
      if (!migrated) return json({'code': 'PGRST205', 'message': 'x'}, 404);
      return json([
        for (final e in photos.entries) {'spot': e.key, 'photo': e.value},
      ]);
    }
    if (path == '/rest/v1/rpc/set_home_photo') {
      if (!migrated) return json({'code': 'PGRST202', 'message': 'x'}, 404);
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final value = body['p_photo'] as String?;
      value == null
          ? photos.remove(body['p_spot'])
          : photos[body['p_spot'] as String] = value;
      return http.Response('', 204, request: request);
    }
    if (path.startsWith('/storage/v1/object/')) {
      if (request.method == 'POST') return json({'Key': path, 'Id': '1'});
      downloads++;
      return http.Response.bytes(png, 200, request: request);
    }
    return json({}, 404);
  }
}

void main() {
  late SupabaseClient client;
  late SupabaseWeddingRepository repository;
  late SharedPreferences prefs;
  late Directory folder;
  Uint8List? picked;

  Future<void> settle(WidgetTester tester, [bool Function()? done]) async {
    // Real decoding and files take longer when the whole suite is running.
    for (var i = 0; i < 300; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 15)),
      );
      await tester.pump(const Duration(milliseconds: 50));
      if (i >= 8 && (done == null || done())) return;
    }
  }

  Future<void> login(WidgetTester tester, Server server) async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    folder = Directory.systemTemp.createTempSync('home-photos');
    addTearDown(() => folder.deleteSync(recursive: true));
    picked = png;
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
  }

  /// Mounting again with the same preferences and folder is a new launch.
  Future<void> launch(
    WidgetTester tester,
    Widget page, [
    bool Function()? done,
  ]) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          preferencesProvider.overrideWithValue(prefs),
          repositoryProvider.overrideWithValue(repository),
          homePhotoPickerProvider.overrideWithValue(() async => picked),
          homePhotoFileProvider.overrideWithValue(
            (source) async => File('${folder.path}/${source.split('/').last}'),
          ),
        ],
        child: MaterialApp(
          theme: weddingTheme(),
          home: Scaffold(body: SingleChildScrollView(child: page)),
        ),
      ),
    );
    await settle(tester, done);
  }

  final chosen = find.byWidgetPredicate(
    (w) => w is Image && w.image is MemoryImage,
  );
  bool shown() => chosen.evaluate().isNotEmpty;
  bool fallback() => find.byType(Photo).evaluate().isNotEmpty;
  bool says(String text) => find.text(text).evaluate().isNotEmpty;
  const hero = HomePhoto(HomeSpot.hero, daily: daily, height: 200);

  testWidgets('A photo is chosen, shared, then reset', (tester) async {
    final server = Server();
    await login(tester, server);
    await launch(tester, const HomePhotosPanel());
    expect(find.text('Change chaque jour'), findsNWidgets(2));
    expect(find.text('Rétablir'), findsNothing);

    picked = null;
    await tester.tap(find.byKey(const ValueKey('change-hero')));
    await settle(tester);
    expect(server.photos, isEmpty);

    picked = png;
    await tester.tap(find.byKey(const ValueKey('change-hero')));
    await settle(
      tester,
      () => shown() && says('L’accueil est à jour pour vous deux.'),
    );
    expect(server.photos.keys, ['hero']);
    expect(server.photos['hero'], startsWith('storage:wedding-photos/$uid/'));
    expect(chosen, findsOneWidget);
    expect(find.text('L’accueil est à jour pour vous deux.'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('reset-hero')));
    await settle(tester, () => server.photos.isEmpty && !shown());
    expect(server.photos, isEmpty);
    expect(chosen, findsNothing);
    expect(tester.takeException(), isNull);
    unawaited(client.dispose());
  });

  testWidgets('A photo changed on the other phone arrives on refresh', (
    tester,
  ) async {
    final server = Server();
    await login(tester, server);
    await launch(tester, hero);
    expect(find.byType(Photo), findsOneWidget);
    server.photos['hero'] = photo(1);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(HomePhoto)),
    );
    unawaited(container.read(homePhotosProvider.notifier).refresh());
    await settle(tester, shown);
    expect(chosen, findsOneWidget);
    unawaited(client.dispose());
  });

  testWidgets('Offline launch keeps the chosen photo, else the daily one', (
    tester,
  ) async {
    final server = Server()..photos['hero'] = photo(1);
    await login(tester, server);
    await launch(tester, hero, shown);
    expect(server.downloads, 1);

    server.offline = true;
    await launch(tester, hero, shown);
    expect(chosen, findsOneWidget);
    expect(server.downloads, 1);

    for (final file in folder.listSync()) {
      file.deleteSync();
    }
    await launch(tester, hero, fallback);
    expect(chosen, findsNothing);
    expect(find.byType(Photo), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    unawaited(client.dispose());
  });

  testWidgets('Before the migration, home works and choosing says so', (
    tester,
  ) async {
    await login(tester, Server()..migrated = false);
    await launch(tester, const HomePhotosPanel());
    await tester.tap(find.byKey(const ValueKey('change-bottom')));
    await settle(
      tester,
      () => says('Le choix des photos ouvrira très bientôt.'),
    );
    expect(
      find.text('Le choix des photos ouvrira très bientôt.'),
      findsOneWidget,
    );
    expect(chosen, findsNothing);
    unawaited(client.dispose());
  });
}
