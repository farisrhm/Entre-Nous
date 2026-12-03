import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../app/theme.dart';
import '../domain/little_sign.dart';

const signReplyColor = Color(0xFFA66350);

/// Shared square surface: thumbnails, recording and replay have identical geometry.
class SignPaper extends StatelessWidget {
  final SignGesture first;
  final SignGesture? second;
  final int? playhead;
  final Widget? child;
  const SignPaper({
    super.key,
    required this.first,
    this.second,
    this.playhead,
    this.child,
  });
  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 1,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFFFFFCF5),
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: Palette.forest.withValues(alpha: .07),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: CustomPaint(
          painter: _PaperPainter(),
          foregroundPainter: _InkPainter(first, second, playhead),
          child: child ?? const SizedBox.expand(),
        ),
      ),
    ),
  );
}

class _PaperPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFFDF7), Color(0xFFF4EDDF)],
        ).createShader(rect),
    );
    final grain = Paint()..color = Palette.forest.withValues(alpha: .035);
    final random = math.Random(17);
    for (var i = 0; i < 500; i++) {
      canvas.drawCircle(
        Offset(
          random.nextDouble() * size.width,
          random.nextDouble() * size.height,
        ),
        .35,
        grain,
      );
    }
    final gold = Paint()
      ..color = Palette.gold.withValues(alpha: .38)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .7;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(10), const Radius.circular(19)),
      gold,
    );
    // Quiet botanical corners; the usable drawing plane stays unobstructed.
    for (final flip in [false, true]) {
      canvas.save();
      if (flip) {
        canvas.translate(size.width, size.height);
        canvas.rotate(math.pi);
      }
      canvas.translate(20, 20);
      final branch = Path()
        ..moveTo(0, 32)
        ..quadraticBezierTo(5, 12, 26, 0);
      canvas.drawPath(branch, gold);
      for (var i = 0; i < 3; i++) {
        final x = 5.0 + i * 6, y = 24.0 - i * 8;
        canvas.drawPath(
          Path()
            ..moveTo(x, y)
            ..quadraticBezierTo(x - 7, y - 10, x + 1, y - 10)
            ..quadraticBezierTo(x + 4, y - 4, x, y),
          gold,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_PaperPainter oldDelegate) => false;
}

class _InkPainter extends CustomPainter {
  final SignGesture first;
  final SignGesture? second;
  final int? playhead;
  _InkPainter(this.first, this.second, this.playhead);
  @override
  void paint(Canvas canvas, Size size) {
    void draw(SignGesture g, Color color, int time) {
      final ink = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * .008
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      for (final stroke in g.visibleAt(time)) {
        final points = stroke
            .map((p) => Offset(p.dx * size.width, p.dy * size.height))
            .toList();
        if (points.length == 1) {
          canvas.drawCircle(
            points.first,
            ink.strokeWidth / 2,
            Paint()..color = color,
          );
          continue;
        }
        final path = Path()..addPolygon(points, false);
        canvas.drawPath(path, ink);
      }
    }

    draw(first, Palette.forest, playhead ?? first.duration);
    if (second != null) {
      draw(
        second!,
        signReplyColor,
        playhead == null ? second!.duration : playhead! - first.duration - 650,
      );
    }
  }

  @override
  bool shouldRepaint(_InkPainter old) => true;
}
