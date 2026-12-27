import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jusqua_nous/app/theme.dart';
import 'package:jusqua_nous/core/application/providers.dart';
import 'package:jusqua_nous/features/story/film/film_scene.dart';
import 'package:jusqua_nous/features/story/film/film_exporter.dart';
import 'package:jusqua_nous/features/story/film/memory_film_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'timeline covers every photo, caps duration and crossfades smoothly',
    () {
      for (var count = 2; count <= 8; count++) {
        final timeline = FilmTimeline(count);
        expect(timeline.duration, inInclusiveRange(16, 28));
        for (var i = 0; i < count; i++) {
          expect(timeline.opacity(i, timeline.start(i)), 1);
          expect(
            timeline.opacity(i, timeline.start(i) - .35),
            closeTo(.5, .001),
          );
          if (i > 0) {
            expect(timeline.opacity(i - 1, timeline.start(i) - .35), 1);
          }
        }
      }
      expect(() => FilmTimeline(1), throwsArgumentError);
      expect(FilmTimeline(9).duration, 28);
      expect(FilmTimeline(31).duration, inInclusiveRange(56, 57));
      expect(() => FilmTimeline(32), throwsArgumentError);
    },
  );
  test('music has correct WAV size, duration and fade to silence', () async {
    final source = (await rootBundle.load(
      'assets/audio/notre-film.wav',
    )).buffer.asUint8List();
    for (final duration in [16.0, 28.0, 56.7]) {
      final audio = trimFilmAudio((source, duration));
      final data = ByteData.sublistView(audio);
      expect(data.getUint32(40, Endian.little), (duration * 22050 * 2).round());
      expect(data.getInt16(44, Endian.little), 0);
      expect(data.getInt16(audio.length - 2, Endian.little), 0);
      expect(audio.length, data.getUint32(4, Endian.little) + 8);
    }
  });
  test(
    'unavailable photos fail before native export; early cancellation is clean',
    () async {
      final calls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(FilmExporter.channel, (call) async {
            calls.add(call.method);
            return null;
          });
      final job = FilmExporter();
      await expectLater(
        job.create(
          sources: ['broken', 'broken'],
          title: 'Nous',
          music: false,
          reduceMotion: true,
          progress: (_, _) {},
        ),
        throwsStateError,
      );
      expect(calls, isEmpty);
      final cancelled = FilmExporter()..cancel();
      await expectLater(
        cancelled.create(
          sources: ['broken', 'broken'],
          title: 'Nous',
          music: false,
          reduceMotion: true,
          progress: (_, _) {},
        ),
        throwsA(isA<FilmCancelled>()),
      );
      expect(calls, isEmpty);
    },
  );
  test('paired photos share one scene and need complete pairs', () async {
    final images = <ui.Image>[];
    for (final name in ['home_1.jpg', 'home_2.jpg']) {
      final bytes = await rootBundle.load('assets/images/$name');
      final codec = await ui.instantiateImageCodec(bytes.buffer.asUint8List());
      images.add((await codec.getNextFrame()).image);
      codec.dispose();
    }
    final paired = await pairPhotos(images[0], images[1]);
    expect((paired.width, paired.height), (660, 880));
    final scene = FilmScene([paired, paired.clone()], 'Le film de janvier');
    final frame = await scene.frame(4);
    final png = await frame.toByteData(format: ui.ImageByteFormat.png);
    await File(
      '/tmp/memory-film-pair.png',
    ).writeAsBytes(png!.buffer.asUint8List());
    frame.dispose();
    scene.dispose();
    for (final image in images) {
      image.dispose();
    }
    await expectLater(
      FilmExporter().create(
        sources: ['broken', 'broken', 'broken'],
        title: 'Nous',
        music: false,
        reduceMotion: true,
        pairs: true,
        progress: (_, _) {},
      ),
      throwsArgumentError,
    );
  });
  testWidgets(
    'small screen, large text and insufficient photos remain usable',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [preferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp(
            theme: weddingTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.6)),
              child: child!,
            ),
            home: const MemoryFilmPage(
              title: 'Un merveilleux souvenir à revivre ensemble',
              photos: [],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Créer notre film'), 250);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Créer notre film'),
            )
            .onPressed,
        isNull,
      );
      expect(tester.takeException(), isNull);
    },
  );
  test('render film composition for visual review', () async {
    final loader = FontLoader('Cormorant Garamond')
      ..addFont(rootBundle.load('assets/fonts/CormorantGaramond.ttf'));
    await loader.load();
    final sans = FontLoader('DM Sans')
      ..addFont(rootBundle.load('assets/fonts/DMSans.ttf'));
    await sans.load();
    final images = <ui.Image>[];
    for (final name in ['home_1.jpg', 'home_2.jpg']) {
      final bytes = await rootBundle.load('assets/images/$name');
      final codec = await ui.instantiateImageCodec(
        bytes.buffer.asUint8List(),
        targetWidth: 1000,
      );
      images.add((await codec.getNextFrame()).image);
      codec.dispose();
    }
    final scene = FilmScene(images, 'Nos plus beaux instants');
    for (final time in [0.0, 4.0, 15.0]) {
      final image = await scene.frame(time);
      expect(image.width, 720);
      expect(image.height, 1280);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      await File(
        '/tmp/memory-film-${time.toInt()}.png',
      ).writeAsBytes(png!.buffer.asUint8List());
      image.dispose();
    }
    scene.dispose();
  });
}
