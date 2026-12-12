import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../../../app/theme.dart';

/// One deterministic scene for preview/export: no wall clock or network access.
class FilmTimeline {
  final int photoCount;
  FilmTimeline(this.photoCount) {
    if (photoCount < 2 || photoCount > 8) {
      throw ArgumentError('Un film contient entre 2 et 8 photos.');
    }
  }
  double get duration => (photoCount * 3.0 + 4).clamp(16, 28).toDouble();
  double get photoDuration => (duration - 4) / photoCount;
  double start(int index) => 2 + index * photoDuration;
  double opacity(int index, double time) {
    final startAt = start(index);
    final endAt = startAt + photoDuration;
    if (time < startAt - .7 || time > endAt) return 0;
    return ((time - startAt + .7) / .7).clamp(0, 1).toDouble();
  }
}

class FilmScene {
  final List<ui.Image> photos;
  final String title;
  final bool reduceMotion;
  late final timeline = FilmTimeline(photos.length);
  FilmScene(this.photos, this.title, {this.reduceMotion = false});
  static const width = 720;
  static const height = 1280;
  static const fps = 24;

  void paint(Canvas canvas, double time) {
    const bounds = Rect.fromLTWH(0, 0, 720, 1280);
    canvas.drawRect(bounds, Paint()..color = Palette.ivory);
    // Fine double frame and a quiet botanical corner.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(24, 24, 672, 1232),
        const Radius.circular(30),
      ),
      Paint()
        ..color = Palette.gold.withValues(alpha: .42)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    _text(
      canvas,
      'LE FILM DE NOUS',
      0,
      65,
      720,
      17,
      Palette.forest,
      spacing: 4,
    );
    _text(
      canvas,
      title,
      60,
      109,
      600,
      40,
      Palette.forest,
      serif: true,
      maxLines: 2,
    );
    final photoRect = const Rect.fromLTWH(48, 240, 624, 832);
    final clip = RRect.fromRectAndRadius(photoRect, const Radius.circular(16));
    canvas.drawRRect(
      clip.shift(const Offset(0, 5)),
      Paint()
        ..color = Palette.forest.withValues(alpha: .07)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
    );
    canvas.save();
    canvas.clipRRect(clip);
    canvas.drawRect(photoRect, Paint()..color = Palette.cream);
    for (var i = 0; i < photos.length; i++) {
      final opacity = timeline.opacity(i, time);
      if (opacity <= 0) continue;
      final p = ((time - timeline.start(i)) / timeline.photoDuration).clamp(
        0.0,
        1.0,
      );
      final image = photos[i];
      final zoom = reduceMotion ? 1.0 : 1 + .045 * (i.isEven ? p : 1 - p);
      final scale =
          math.max(
            photoRect.width / image.width,
            photoRect.height / image.height,
          ) *
          zoom;
      final source = Rect.fromCenter(
        center: Offset(image.width / 2, image.height / 2),
        width: photoRect.width / scale,
        height: photoRect.height / scale,
      );
      canvas.drawImageRect(
        image,
        source,
        photoRect,
        Paint()
          ..filterQuality = FilterQuality.medium
          ..color = Colors.white.withValues(alpha: opacity),
      );
    }
    canvas.restore();
    _text(
      canvas,
      'Un instant. Toute notre histoire.',
      30,
      1128,
      660,
      25,
      Palette.forest,
      serif: true,
    );
    _text(
      canvas,
      'ALYSSA  ·  FARIS',
      30,
      1185,
      660,
      13,
      Palette.forest.withValues(alpha: .7),
      spacing: 3,
    );
    // Opening title and closing monogram dissolve into the same paper.
    final opening = ((2 - time) / .8).clamp(0.0, 1.0);
    final closing = ((time - (timeline.duration - 2.8)) / .8).clamp(0.0, 1.0);
    final veil = math.max(opening, closing);
    if (veil > 0) {
      canvas.drawRect(
        const Rect.fromLTWH(40, 220, 640, 885),
        Paint()..color = Palette.ivory.withValues(alpha: veil),
      );
      _text(
        canvas,
        closing > opening ? 'A & F' : 'Il était une fois,\nnous.',
        60,
        545,
        600,
        closing > opening ? 100 : 66,
        Palette.forest.withValues(alpha: veil),
        serif: true,
        maxLines: 2,
      );
      _text(
        canvas,
        closing > opening
            ? 'ET TANT D’INSTANTS À VENIR'
            : 'UN SOUVENIR À REVIVRE',
        60,
        760,
        600,
        14,
        Palette.forest.withValues(alpha: veil),
        spacing: 3,
      );
    }
    final ink = Paint()
      ..color = Palette.gold.withValues(alpha: .65)
      ..strokeWidth = 1.3
      ..style = PaintingStyle.stroke;
    for (final flip in [false, true]) {
      canvas.save();
      canvas.translate(flip ? 662 : 58, 1108);
      if (flip) canvas.scale(-1, 1);
      canvas.drawPath(
        Path()
          ..moveTo(0, 0)
          ..quadraticBezierTo(28, -5, 44, -30),
        ink,
      );
      for (var j = 0; j < 3; j++) {
        final x = j * 10.0;
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(x + 13, -j * 6 - 8),
            width: 15,
            height: 6,
          ),
          ink,
        );
      }
      canvas.restore();
    }
  }

  void _text(
    Canvas canvas,
    String text,
    double x,
    double y,
    double width,
    double size,
    Color color, {
    bool serif = false,
    double spacing = 0,
    int maxLines = 1,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: serif ? 'Cormorant Garamond' : 'DM Sans',
          fontSize: size,
          height: 1.15,
          letterSpacing: spacing,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      maxLines: maxLines,
      ellipsis: '…',
    )..layout(minWidth: width, maxWidth: width);
    painter.paint(canvas, Offset(x, y));
    painter.dispose();
  }

  Future<ui.Image> frame(double time) async {
    final recorder = ui.PictureRecorder();
    paint(Canvas(recorder), time);
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(width, height);
    } finally {
      picture.dispose();
    }
  }

  void dispose() {
    for (final photo in photos) {
      photo.dispose();
    }
  }
}
