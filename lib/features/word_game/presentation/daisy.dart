import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../app/theme.dart';
import '../domain/word_game.dart';

/// Ce que dit la marguerite après chaque pétale perdu.
const daisyWords = [
  'Sept pétales, sept chances.',
  'Je t’aime…',
  'un peu…',
  'beaucoup…',
  'tendrement…',
  'passionnément…',
  'à la folie ! Plus qu’un pétale.',
  'Plus un seul pétale.',
];

/// Une marguerite à la place du pendu : chaque erreur lui coûte un pétale.
/// Mot trouvé, elle refleurit ; sinon, elle s’endort jusqu’au prochain mot.
class Daisy extends StatefulWidget {
  final int mistakes;
  final WordGameStatus status;

  /// Joue la fin à l’ouverture ; sinon elle s’affiche déjà terminée.
  final bool playEnd;
  final bool still;
  const Daisy({
    super.key,
    required this.mistakes,
    required this.status,
    this.playEnd = false,
    this.still = false,
  });
  @override
  State<Daisy> createState() => _DaisyState();
}

class _DaisyState extends State<Daisy> with TickerProviderStateMixin {
  late final fall = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
    value: 1,
  );
  late final finale = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  );
  bool get over => widget.status != WordGameStatus.playing;

  @override
  void initState() {
    super.initState();
    if (!over) return;
    if (widget.playEnd && !widget.still) {
      finale.forward();
    } else {
      finale.value = 1;
    }
  }

  @override
  void didUpdateWidget(Daisy old) {
    super.didUpdateWidget(old);
    if (widget.still) {
      fall.value = 1;
      finale.value = over ? 1 : 0;
      return;
    }
    final lost = widget.mistakes > old.mistakes;
    if (lost) fall.forward(from: 0);
    if (over && old.status == WordGameStatus.playing) {
      if (!lost) {
        finale.forward(from: 0);
        return;
      }
      // Le dernier pétale se pose avant que la nuit tombe.
      fall.forward(from: 0).whenComplete(() {
        if (mounted) finale.forward(from: 0);
      });
    }
  }

  @override
  void dispose() {
    fall.dispose();
    finale.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: switch (widget.status) {
      WordGameStatus.won => 'La marguerite refleurit, entourée de cœurs',
      WordGameStatus.lost =>
        'La marguerite s’est endormie sous la lune, avec son bonnet de nuit',
      _ =>
        'Une marguerite, ${WordGame.chances - widget.mistakes} pétales sur ${WordGame.chances}',
    },
    child: RepaintBoundary(
      child: AspectRatio(
        aspectRatio: 300 / 210,
        child: CustomPaint(
          painter: _DaisyPainter(
            mistakes: widget.mistakes,
            status: widget.status,
            fall: fall,
            finale: finale,
          ),
        ),
      ),
    ),
  );
}

class _DaisyPainter extends CustomPainter {
  final int mistakes;
  final WordGameStatus status;
  final Animation<double> fall, finale;
  _DaisyPainter({
    required this.mistakes,
    required this.status,
    required this.fall,
    required this.finale,
  }) : super(repaint: Listenable.merge([fall, finale]));

  static const night = Color(0xFF1E2F3B),
      dawn = Color(0xFFFBEBCB),
      blush = Color(0xFFD98C7E);
  static const petal = Rect.fromLTWH(-11, -62, 22, 42);

  /// Avancement d’une étape de la fin, entre [from] et [to].
  double step(double from, double to, [Curve curve = Curves.easeOutCubic]) =>
      curve.transform(((finale.value - from) / (to - from)).clamp(0, 1));

  @override
  void paint(Canvas canvas, Size size) {
    final won = status == WordGameStatus.won && finale.value > 0,
        lost = status == WordGameStatus.lost && finale.value > 0;
    canvas.save();
    canvas.scale(size.width / 300, size.height / 210);
    canvas.clipRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 0, 300, 210),
        const Radius.circular(22),
      ),
    );
    final dusk = lost ? step(0, .4, Curves.easeInOut) : 0.0;
    final glow = won ? step(0, .4) : 0.0;
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 300, 210),
      Paint()
        ..color = Color.lerp(
          Color.lerp(Palette.cream, dawn, glow),
          night,
          dusk,
        )!,
    );
    if (won) _rays(canvas, glow);
    if (lost) _sky(canvas);
    final grass = Color.lerp(Palette.sage, const Color(0xFF3C5348), dusk)!;
    canvas.drawOval(
      const Rect.fromLTWH(-50, 176, 400, 90),
      Paint()..color = grass,
    );

    // La tête penche un peu plus à chaque pétale, et se pose pour dormir.
    final worry = won ? 0.0 : mistakes / WordGame.chances;
    final sleep = lost ? step(.1, .5, Curves.easeInOut) : 0.0;
    final head = Offset(
      150 + worry * 8 + sleep * 10,
      84 + worry * 6 + sleep * 14 - (won ? step(0, .5) * 4 : 0),
    );
    _stem(canvas, head, grass);

    for (var i = 0; i < mistakes; i++) {
      _fallen(canvas, i, head, won ? 1 - step(0, .2) : 1);
    }

    canvas.save();
    canvas.translate(head.dx, head.dy);
    canvas.rotate(worry * .16 + sleep * .22);
    if (won) {
      final beat = math.sin(step(.45, 1, Curves.linear) * math.pi * 3);
      canvas.scale(1 + .05 * beat * (1 - finale.value));
      // Une seconde couronne dorée : elle revient plus belle qu’avant.
      for (var i = 0; i < 7; i++) {
        final grow = step(.3 + i * .04, .6 + i * .04, Curves.easeOutBack);
        _petal(
          canvas,
          (i + .5) * math.pi * 2 / 7,
          grow * 1.08,
          const Color(0xFFF0D59B),
        );
      }
    }
    for (var i = 0; i < WordGame.chances; i++) {
      final grow = i >= mistakes
          ? 1.0
          : won
          ? step(.05 + i * .05, .35 + i * .05, Curves.easeOutBack)
          : 0.0;
      _petal(canvas, i * math.pi * 2 / 7, grow, Colors.white);
    }
    _face(canvas, won: won, lost: lost, sleep: sleep);
    canvas.restore();
    if (won) _hearts(canvas, head);
    if (lost) _dreams(canvas, head);
    canvas.restore();
  }

  void _petal(Canvas canvas, double angle, double scale, Color color) {
    if (scale <= 0) return;
    canvas.save();
    canvas.rotate(angle);
    canvas.scale(scale);
    canvas.drawOval(petal, Paint()..color = color);
    canvas.drawOval(
      petal,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8
        ..color = Palette.gold.withValues(alpha: .7),
    );
    canvas.restore();
  }

  /// Le pétale tombe en se balançant, puis reste dans l’herbe.
  void _fallen(Canvas canvas, int i, Offset head, double opacity) {
    if (opacity <= 0) return;
    final t = i == mistakes - 1 ? fall.value : 1.0;
    final angle = i * math.pi * 2 / 7;
    final start = head + Offset(math.sin(angle), -math.cos(angle)) * 41;
    final end = Offset(44 + ((i * 3) % 7) * 35, 188 + (i % 3) * 5);
    final drop = Curves.easeIn.transform(t);
    final sway = math.sin(t * math.pi * 3) * 14 * (1 - t);
    canvas.save();
    canvas.translate(
      start.dx + (end.dx - start.dx) * t + sway,
      start.dy + (end.dy - start.dy) * drop,
    );
    canvas.rotate(angle + (1.35 + i * .3 - angle) * t);
    canvas.scale(1 - .3 * t);
    final shape = petal.shift(const Offset(0, 41));
    canvas.drawOval(
      shape,
      Paint()..color = Colors.white.withValues(alpha: opacity * .95),
    );
    canvas.drawOval(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8
        ..color = Palette.gold.withValues(alpha: opacity * .7),
    );
    canvas.restore();
  }

  void _stem(Canvas canvas, Offset head, Color grass) {
    final green = Color.lerp(Palette.forest, grass, .25)!;
    canvas.drawPath(
      Path()
        ..moveTo(146, 200)
        ..quadraticBezierTo(138, 150, head.dx, head.dy),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..color = green,
    );
    for (final side in const [-1.0, 1.0]) {
      canvas.save();
      canvas.translate(144, side < 0 ? 176 : 166);
      canvas.scale(side, 1);
      canvas.drawPath(
        Path()
          ..moveTo(0, 0)
          ..quadraticBezierTo(14, -22, 40, -18)
          ..quadraticBezierTo(28, 4, 0, 0),
        Paint()..color = green,
      );
      canvas.restore();
    }
  }

  void _face(
    Canvas canvas, {
    required bool won,
    required bool lost,
    required double sleep,
  }) {
    canvas.drawCircle(Offset.zero, 25, Paint()..color = Palette.gold);
    canvas.drawCircle(
      Offset.zero,
      25,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Palette.brown.withValues(alpha: .25),
    );
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..color = Palette.brown;
    for (final x in const [-9.0, 9.0]) {
      canvas.drawCircle(
        Offset(x * 1.6, 6),
        4,
        Paint()..color = blush.withValues(alpha: won ? .75 : .4),
      );
      if (won || sleep > .5) {
        // Yeux plissés de joie, ou paupières closes.
        final up = won ? -5.0 : 4.0;
        canvas.drawPath(
          Path()
            ..moveTo(x - 4, -3)
            ..quadraticBezierTo(x, -3 + up, x + 4, -3),
          line,
        );
      } else {
        canvas.drawCircle(
          Offset(x, -4),
          mistakes >= 5 ? 3.1 : 2.5,
          Paint()..color = Palette.brown,
        );
      }
    }
    final smile = won
        ? 11.0
        : lost
        ? 4.0
        : 8.0 - mistakes * 1.9;
    canvas.drawPath(
      Path()
        ..moveTo(-7, 8 - smile / 4)
        ..quadraticBezierTo(0, 8 + smile * .75, 7, 8 - smile / 4),
      line,
    );
    if (!won && !lost && mistakes >= 5) {
      canvas.drawPath(
        Path()
          ..moveTo(20, -20)
          ..quadraticBezierTo(27, -9, 20, -8)
          ..quadraticBezierTo(13, -9, 20, -20),
        Paint()..color = const Color(0xFF9DBBCB),
      );
    }
    if (lost) {
      final drop = step(.35, .7, Curves.bounceOut);
      if (drop <= 0) return;
      canvas.save();
      canvas.translate(0, -90 * (1 - drop));
      canvas.drawPath(
        Path()
          ..moveTo(-23, -15)
          ..quadraticBezierTo(-8, -58, 36, -42)
          ..quadraticBezierTo(22, -34, 23, -15)
          ..close(),
        Paint()..color = const Color(0xFF7D95A8),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-27, -20, 54, 9),
          const Radius.circular(5),
        ),
        Paint()..color = Palette.ivory,
      );
      canvas.drawCircle(
        const Offset(37, -41),
        6,
        Paint()..color = Palette.ivory,
      );
      canvas.restore();
    }
  }

  void _rays(Canvas canvas, double glow) {
    canvas.save();
    canvas.translate(150, 84);
    canvas.rotate(finale.value * .25);
    final paint = Paint()..color = Palette.gold.withValues(alpha: .13 * glow);
    for (var i = 0; i < 12; i++) {
      canvas.rotate(math.pi / 6);
      canvas.drawPath(
        Path()
          ..moveTo(0, 0)
          ..lineTo(-20, -240 * glow)
          ..lineTo(20, -240 * glow)
          ..close(),
        paint,
      );
    }
    canvas.restore();
  }

  void _hearts(Canvas canvas, Offset head) {
    const spots = [
      (44.0, 62.0, 1.0),
      (256.0, 54.0, 1.1),
      (72.0, 28.0, .7),
      (226.0, 22.0, .75),
      (30.0, 116.0, .7),
      (272.0, 108.0, .7),
      (64.0, 148.0, .85),
      (238.0, 146.0, .9),
      (104.0, 14.0, .5),
      (196.0, 12.0, .5),
    ];
    for (final (i, (x, y, scale)) in spots.indexed) {
      final t = step(.35 + i * .03, .7 + i * .03, Curves.easeOutBack);
      if (t <= 0) continue;
      canvas.save();
      canvas.translate(
        head.dx + (x - head.dx) * t,
        head.dy + (y - head.dy) * t + math.sin(finale.value * 6 + i) * 2,
      );
      canvas.rotate((i.isEven ? -1 : 1) * .18);
      canvas.scale(scale * t);
      canvas.drawPath(
        Path()
          ..moveTo(0, 9)
          ..cubicTo(-18, -3, -10, -16, 0, -6)
          ..cubicTo(10, -16, 18, -3, 0, 9),
        Paint()..color = i % 3 == 0 ? Palette.gold : blush,
      );
      canvas.restore();
    }
  }

  void _sky(Canvas canvas) {
    final show = step(.2, .6);
    final moon = Offset(56, 50 + 40 * (1 - show));
    for (var i = 0; i < 16; i++) {
      final star = Offset((i * 67.0 + 20) % 300, 12 + (i * 37.0) % 120);
      if ((star - const Offset(56, 50)).distance < 32) continue;
      final twinkle = .55 + .45 * math.sin(finale.value * 9 + i * 1.7);
      canvas.drawCircle(
        star,
        i % 4 == 0 ? 1.8 : 1.1,
        Paint()..color = Palette.ivory.withValues(alpha: show * twinkle),
      );
    }
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addOval(Rect.fromCircle(center: moon, radius: 21)),
        Path()..addOval(
          Rect.fromCircle(center: moon + const Offset(11, -6), radius: 18),
        ),
      ),
      Paint()..color = const Color(0xFFF0D59B).withValues(alpha: show),
    );
  }

  void _dreams(Canvas canvas, Offset head) {
    for (var i = 0; i < 3; i++) {
      final show = step(.6 + i * .12, .76 + i * .12);
      if (show <= 0) continue;
      final text = TextPainter(
        text: TextSpan(
          text: 'z',
          style: TextStyle(
            fontFamily: 'Cormorant Garamond',
            fontStyle: FontStyle.italic,
            fontSize: 20.0 + i * 8,
            color: Palette.ivory.withValues(alpha: show * .9),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(
        canvas,
        head + Offset(58.0 + i * 17, -52.0 - i * 17 + 8 * (1 - show)),
      );
      text.dispose();
    }
  }

  @override
  bool shouldRepaint(_DaisyPainter old) =>
      old.mistakes != mistakes || old.status != status;
}
