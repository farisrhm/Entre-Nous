import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import '../../../core/data/private_photos.dart';
import 'film_scene.dart';

class FilmCancelled implements Exception {}

/// Serial, bounded-memory export. Each frame is acknowledged before the next.
class FilmExporter {
  static const channel = MethodChannel('jusqua_nous/memory_film');
  bool cancelled = false;
  Directory? directory;
  void cancel() => cancelled = true;
  void _check() {
    if (cancelled) throw FilmCancelled();
  }

  Future<Uint8List> _bytes(
    String source,
    PrivatePhotoRepository? repository,
  ) async {
    if (source.startsWith(PrivatePhotos.prefix)) {
      if (repository == null) {
        throw StateError('Reconnecte-toi pour charger les photos.');
      }
      return repository
          .downloadPhoto(source)
          .timeout(const Duration(seconds: 30));
    }
    if (source.startsWith('asset:')) {
      return (await rootBundle.load(source.substring(6))).buffer.asUint8List();
    }
    if (source.startsWith('data:image/')) {
      return base64Decode(source.split(',').last);
    }
    if (source.startsWith('https://')) {
      final client = http.Client();
      try {
        final response = await client
            .send(http.Request('GET', Uri.parse(source)))
            .timeout(const Duration(seconds: 20));
        if (response.statusCode != 200) {
          throw StateError('Une photo n’est pas disponible.');
        }
        final builder = BytesBuilder(copy: false);
        await for (final chunk in response.stream.timeout(
          const Duration(seconds: 20),
        )) {
          _check();
          builder.add(chunk);
          if (builder.length > PrivatePhotos.maxBytes) {
            throw StateError('Photo trop volumineuse.');
          }
        }
        return builder.takeBytes();
      } finally {
        client.close();
      }
    }
    throw StateError('Ce format de photo n’est pas pris en charge.');
  }

  Future<String> create({
    required List<String> sources,
    required String title,
    required bool music,
    required bool reduceMotion,
    PrivatePhotoRepository? repository,
    // Each two consecutive photos share one scene.
    bool pairs = false,
    required void Function(double, String) progress,
  }) async {
    if (pairs && sources.length.isOdd) {
      throw ArgumentError('Chaque instant réunit deux photos.');
    }
    FilmTimeline(pairs ? sources.length ~/ 2 : sources.length);
    final photos = <ui.Image>[];
    FilmScene? scene;
    var started = false;
    try {
      for (var i = 0; i < sources.length; i++) {
        _check();
        progress(
          i / sources.length * .12,
          'Préparation des photos · ${i + 1}/${sources.length}',
        );
        final bytes = await _bytes(sources[i], repository);
        _check();
        final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
        final descriptor = await ui.ImageDescriptor.encoded(buffer);
        try {
          // Decode only the resolution needed by the 720p composition.
          final ratio =
              1440 /
              (descriptor.width > descriptor.height
                  ? descriptor.width
                  : descriptor.height);
          final codec = await descriptor.instantiateCodec(
            targetWidth: ratio < 1
                ? (descriptor.width * ratio).round()
                : descriptor.width,
          );
          try {
            photos.add((await codec.getNextFrame()).image);
          } finally {
            codec.dispose();
          }
        } finally {
          descriptor.dispose();
          buffer.dispose();
        }
        // Merge at once: a whole month of full photos must not stay in memory.
        if (pairs && i.isOdd) {
          final bottom = photos.removeLast(), top = photos.removeLast();
          try {
            photos.add(await pairPhotos(top, bottom));
          } finally {
            top.dispose();
            bottom.dispose();
          }
        }
      }
      _check();
      scene = FilmScene(photos, title, reduceMotion: reduceMotion);
      directory = await Directory(
        '${(await getTemporaryDirectory()).path}/memory-film-${DateTime.now().microsecondsSinceEpoch}',
      ).create();
      final output = '${directory!.path}/notre-film.mp4';
      String? audio;
      if (music) {
        final source = await rootBundle.load('assets/audio/notre-film.wav');
        final wav = await compute(trimFilmAudio, (
          source.buffer.asUint8List(),
          scene.timeline.duration,
        ));
        audio = '${directory!.path}/music.wav';
        await File(audio).writeAsBytes(wav, flush: true);
      }
      _check();
      await channel.invokeMethod('start', {
        'path': output,
        'width': FilmScene.width,
        'height': FilmScene.height,
        'fps': FilmScene.fps,
      });
      started = true;
      final frames = (scene.timeline.duration * FilmScene.fps).round();
      for (var frame = 0; frame < frames; frame++) {
        _check();
        final image = await scene.frame(frame / FilmScene.fps);
        try {
          final bytes = await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          _check();
          await channel.invokeMethod('frame', {
            'rgba': bytes!.buffer.asUint8List(),
            'index': frame,
          });
        } finally {
          image.dispose();
        }
        if (frame % 6 == 0) {
          progress(.12 + .8 * frame / frames, 'Vos instants prennent vie…');
        }
        await Future<void>.delayed(Duration.zero);
      }
      _check();
      progress(.94, 'La dernière touche…');
      await channel.invokeMethod('finish', {'audio': audio, 'frames': frames});
      started = false;
      _check();
      progress(1, 'Votre film est prêt');
      return output;
    } catch (_) {
      if (started) {
        try {
          await channel.invokeMethod('cancel');
        } catch (_) {}
      }
      await cleanup();
      rethrow;
    } finally {
      if (scene != null) {
        scene.dispose();
      } else {
        for (final photo in photos) {
          photo.dispose();
        }
      }
    }
  }

  Future<void> cleanup() async {
    final folder = directory;
    if (folder != null && await folder.exists()) {
      try {
        await folder.delete(recursive: true);
      } catch (_) {}
    }
  }
}

/// PCM mono 22050 Hz source; fades are baked into audio for both platforms.
/// The melody starts again when the film is longer than it.
Uint8List trimFilmAudio((Uint8List, double) args) {
  final (source, duration) = args;
  final samples = (duration * 22050).round();
  final result = Uint8List(44 + samples * 2);
  result.setRange(0, 44, source);
  final data = ByteData.sublistView(result);
  data.setUint32(4, result.length - 8, Endian.little);
  data.setUint32(40, samples * 2, Endian.little);
  final original = ByteData.sublistView(source);
  final available = (source.length - 44) ~/ 2;
  for (var i = 0; i < samples; i++) {
    final gain =
        (i / (22050 * 1.5)).clamp(0.0, 1.0) *
        ((samples - 1 - i) / (22050 * 2)).clamp(0.0, 1.0);
    final sample = original.getInt16(44 + (i % available) * 2, Endian.little);
    data.setInt16(44 + i * 2, (sample * gain).round(), Endian.little);
  }
  return result;
}
