import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:video_player/video_player.dart';
import 'package:jusqua_nous/features/story/film/film_exporter.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'native MP4: music, silent, cancellation, retry and playback',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: Text('Vérification du film de nous')),
        ),
      );
      const sources = [
        'asset:assets/images/home_1.jpg',
        'asset:assets/images/home_2.jpg',
      ];
      for (final music in [true, false]) {
        final job = FilmExporter();
        final path = await job.create(
          sources: sources,
          title: 'Nos plus beaux instants',
          music: music,
          reduceMotion: false,
          progress: (_, _) {},
        );
        expect(await File(path).length(), greaterThan(100000));
        if (music) {
          expect(
            await FilmExporter.channel.invokeMethod<bool>('save', {
              'path': path,
            }),
            true,
          );
        }
        final player = VideoPlayerController.file(File(path));
        await player.initialize();
        expect(player.value.size, const Size(720, 1280));
        expect(player.value.duration.inMilliseconds, closeTo(16000, 200));
        await player.play();
        await Future<void>.delayed(const Duration(milliseconds: 700));
        expect(player.value.hasError, false);
        expect(player.value.position.inMilliseconds, greaterThan(0));
        await player.dispose();
        // Retain this local simulator artifact for external codec inspection.
        debugPrint('FILM_CHECK music=$music path=$path');
      }
      final cancelled = FilmExporter();
      await expectLater(
        cancelled.create(
          sources: sources,
          title: 'Annulation',
          music: false,
          reduceMotion: true,
          progress: (p, _) {
            if (p > .13) cancelled.cancel();
          },
        ),
        throwsA(isA<FilmCancelled>()),
      );
      expect(await cancelled.directory!.exists(), false);
      // Following a cancelled export, a new writer must start successfully.
      final retry = FilmExporter();
      await expectLater(
        retry.create(
          sources: sources,
          title: 'Recommencer',
          music: false,
          reduceMotion: true,
          progress: (p, _) {
            if (p > .14) retry.cancel();
          },
        ),
        throwsA(isA<FilmCancelled>()),
      );
    },
    timeout: const Timeout(Duration(minutes: 8)),
  );
}
