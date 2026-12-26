import 'dart:async';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import '../domain/sweet_words.dart';

Future<List<SweetWord>> loadAvailableSweetWords({AssetBundle? bundle}) async {
  final manifest = await AssetManifest.loadFromAssetBundle(
    bundle ?? rootBundle,
  );
  return SweetWords.available(manifest.listAssets());
}

abstract interface class SweetWordPlayer {
  /// Resolves at the end of playback, or after an explicit stop.
  Future<void> play(String asset);
  Future<void> stop();
  Future<void> dispose();
}

/// Reuses the existing native AVPlayer/ExoPlayer plugin for audio-only M4A.
/// No VideoPlayer widget, network source, autoplay or synthetic voice is used.
class LocalSweetWordPlayer implements SweetWordPlayer {
  _Playback? _active;
  bool _disposed = false;

  @override
  Future<void> play(String asset) async {
    if (_disposed || _active != null) return;
    final controller = VideoPlayerController.asset(
      asset,
      videoPlayerOptions: VideoPlayerOptions(
        mixWithOthers: false,
        allowBackgroundPlayback: false,
      ),
    );
    final playback = _Playback(controller);
    _active = playback;
    void observe() {
      if (controller.value.hasError) {
        playback.error = StateError('Recording could not be played');
        playback.complete();
      } else if (controller.value.isCompleted) {
        playback.complete();
      }
    }

    controller.addListener(observe);
    try {
      await controller.initialize().timeout(const Duration(seconds: 12));
      if (playback.cancelled) return;
      if (controller.value.duration <= Duration.zero) {
        throw StateError('Empty recording');
      }
      await controller.setLooping(false);
      if (playback.cancelled) return;
      await controller.play();
      await playback.finished.future.timeout(
        controller.value.duration + const Duration(seconds: 15),
      );
      if (!playback.cancelled && playback.error != null) {
        throw playback.error!;
      }
    } catch (_) {
      if (!playback.cancelled) rethrow;
    } finally {
      controller.removeListener(observe);
      try {
        await playback.release();
      } finally {
        if (identical(_active, playback)) _active = null;
      }
    }
  }

  @override
  Future<void> stop() async {
    final playback = _active;
    if (playback == null) return;
    playback.cancelled = true;
    playback.complete();
    await playback.release();
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    await stop();
  }
}

class _Playback {
  final VideoPlayerController controller;
  final Completer<void> finished = Completer<void>();
  Future<void>? _release;
  bool cancelled = false;
  Object? error;
  _Playback(this.controller);

  void complete() {
    if (!finished.isCompleted) finished.complete();
  }

  Future<void> release() => _release ??= controller.dispose();
}
