import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../app/theme.dart';
import '../domain/daily_quiz.dart';

class QuizArt extends StatelessWidget {
  final double progress;
  const QuizArt({super.key, this.progress = 0});
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Deux cartes reliées, nos deux regards',
    image: true,
    child: SizedBox(
      height: 180,
      width: 260,
      child: CustomPaint(painter: _QuizArtPainter(progress)),
    ),
  );
}

class _QuizArtPainter extends CustomPainter {
  final double progress;
  _QuizArtPainter(this.progress);
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(0, 40), width: 210, height: 36),
      Paint()
        ..color = Palette.forest.withValues(alpha: .05)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16),
    );
    for (var i = 0; i < 2; i++) {
      canvas.save();
      canvas.translate(i == 0 ? -40 : 40, i == 0 ? 4 : -6);
      canvas.rotate(i == 0 ? -.16 : .14);
      final card = RRect.fromRectAndRadius(
        const Rect.fromLTWH(-45, -65, 90, 130),
        const Radius.circular(13),
      );
      canvas.drawRRect(
        card.shift(const Offset(0, 4)),
        Paint()
          ..color = Palette.forest.withValues(alpha: .08)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );
      canvas.drawRRect(
        card,
        Paint()..color = i == 0 ? Palette.forest : Palette.cream,
      );
      canvas.drawRRect(
        card.deflate(6),
        Paint()
          ..color = Palette.gold.withValues(alpha: .65)
          ..style = PaintingStyle.stroke
          ..strokeWidth = .7,
      );
      final text = TextPainter(
        text: TextSpan(
          text: i == 0 ? 'A' : 'F',
          style: TextStyle(
            fontFamily: 'Cormorant Garamond',
            fontSize: 47,
            color: i == 0 ? Palette.ivory : Palette.forest,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, Offset(-text.width / 2, -text.height / 2));
      text.dispose();
      for (var j = 0; j < 5; j++) {
        canvas.drawCircle(
          Offset(-20 + j * 10, 44),
          2,
          Paint()
            ..color = j < progress * 5
                ? Palette.gold
                : Palette.gold.withValues(alpha: .3),
        );
      }
      canvas.restore();
    }
    final line = Paint()
      ..color = Palette.gold
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    canvas.drawPath(
      Path()
        ..moveTo(-100, 30)
        ..cubicTo(-70, 95, 85, 95, 105, 14),
      line,
    );
    for (var i = 0; i < 3; i++) {
      canvas.save();
      canvas.translate(95 + i * 5, -52 + i * 12);
      canvas.rotate(math.pi / 4);
      canvas.drawRect(
        const Rect.fromLTWH(-2, -2, 4, 4),
        Paint()..color = Palette.gold.withValues(alpha: .6),
      );
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _QuizArtPainter old) => old.progress != progress;
}

class QuizPeople extends StatelessWidget {
  final List<QuizParticipant> people;
  const QuizPeople(this.people, {super.key});
  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    spacing: 34,
    runSpacing: 20,
    children: people
        .map(
          (p) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 50,
                height: 50,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CircularProgressIndicator(
                      value: p.progress / 5,
                      strokeWidth: 2,
                      color: Palette.gold,
                      backgroundColor: Palette.gold.withValues(alpha: .2),
                    ),
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: Palette.forest,
                      child: Text(
                        p.name.isEmpty ? '?' : p.name.characters.first,
                        style: const TextStyle(
                          color: Palette.ivory,
                          fontFamily: 'Cormorant Garamond',
                          fontSize: 26,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(p.name, style: const TextStyle(fontSize: 13)),
              const SizedBox(height: 3),
              Text(
                p.submitted ? 'C’est terminé' : '${p.progress}/5 réponses',
                style: const TextStyle(fontSize: 10, color: Palette.brown),
              ),
            ],
          ),
        )
        .toList(),
  );
}
