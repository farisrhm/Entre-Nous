import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import '../../../app/theme.dart';

class FilmPlayer extends StatelessWidget {
  final VideoPlayerController video;
  final bool fullScreen;
  const FilmPlayer({super.key, required this.video, this.fullScreen = false});
  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      VideoPlayer(video),
      ValueListenableBuilder<VideoPlayerValue>(
        valueListenable: video,
        builder: (context, value, _) => Stack(
          children: [
            // Controls sit in the paper margin, leaving the photograph visible.
            Positioned(
              bottom: 12,
              left: 10,
              child: IconButton.filled(
                tooltip: value.isPlaying ? 'Mettre en pause' : 'Lire le film',
                style: IconButton.styleFrom(
                  backgroundColor: Palette.forest.withValues(alpha: .85),
                  foregroundColor: Palette.ivory,
                ),
                icon: Icon(value.isPlaying ? Icons.pause : Icons.play_arrow),
                onPressed: () async {
                  if (value.isPlaying) {
                    await video.pause();
                  } else {
                    if (value.position >= value.duration) {
                      await video.seekTo(Duration.zero);
                    }
                    await video.play();
                  }
                },
              ),
            ),
            Positioned(
              bottom: 12,
              right: 10,
              child: IconButton.filled(
                tooltip: fullScreen ? 'Quitter le plein écran' : 'Plein écran',
                style: IconButton.styleFrom(
                  backgroundColor: Palette.forest.withValues(alpha: .85),
                  foregroundColor: Palette.ivory,
                ),
                icon: Icon(
                  fullScreen ? Icons.fullscreen_exit : Icons.fullscreen,
                ),
                onPressed: () {
                  if (fullScreen) {
                    Navigator.pop(context);
                  } else {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => Scaffold(
                          backgroundColor: Palette.forest,
                          body: SafeArea(
                            child: Center(
                              child: AspectRatio(
                                aspectRatio: video.value.aspectRatio,
                                child: FilmPlayer(
                                  video: video,
                                  fullScreen: true,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }
                },
              ),
            ),
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: VideoProgressIndicator(
                video,
                allowScrubbing: true,
                colors: const VideoProgressColors(
                  playedColor: Palette.gold,
                  backgroundColor: Palette.cream,
                ),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}
