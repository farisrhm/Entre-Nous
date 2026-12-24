import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/providers.dart';
import '../config/wedding_config.dart';

/// The same Paris-midnight boundary as the first calendar surprise.
/// A one-day celebration on 25 December 2026, independent of device timezone.
bool isChristmasSnowDay(DateTime now) =>
    !now.isBefore(WeddingConfig.calendarStart) &&
    now.isBefore(WeddingConfig.calendarStart.add(const Duration(days: 1)));

class ChristmasSnow extends ConsumerWidget {
  final Widget child;
  const ChristmasSnow({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(
      clockProvider.select(
        (clock) => isChristmasSnowDay(clock.value ?? DateTime.now()),
      ),
    );
    final reduceMotion = ref.watch(
      settingsProvider.select((settings) => settings.reduceMotion),
    );
    return SnowfallOverlay(
      enabled: enabled,
      reduceMotion: reduceMotion,
      child: child,
    );
  }
}

/// Decorative only: no pointer interception or accessibility-tree content.
class SnowfallOverlay extends StatelessWidget {
  final Widget child;
  final bool enabled;
  final bool reduceMotion;
  const SnowfallOverlay({
    super.key,
    required this.child,
    required this.enabled,
    this.reduceMotion = false,
  });

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      child,
      if (enabled && !reduceMotion && !MediaQuery.disableAnimationsOf(context))
        const Positioned.fill(
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: RepaintBoundary(child: _FallingSnow()),
            ),
          ),
        ),
    ],
  );
}

class _FallingSnow extends StatefulWidget {
  const _FallingSnow();
  @override
  State<_FallingSnow> createState() => _FallingSnowState();
}

class _FallingSnowState extends State<_FallingSnow>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 36),
  );
  bool foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final state = WidgetsBinding.instance.lifecycleState;
    foreground = state == null || state == AppLifecycleState.resumed;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    syncAnimation();
  }

  void syncAnimation() {
    if (foreground && TickerMode.valuesOf(context).enabled) {
      if (!controller.isAnimating) controller.repeat();
    } else {
      controller.stop();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    syncAnimation();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _SnowPainter(controller));
}

class _SnowPainter extends CustomPainter {
  static const _ice = Color(0xFF8FA9BC);
  final Animation<double> progress;
  _SnowPainter(this.progress) : super(repaint: progress);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final random = math.Random(25122026);
    final count = (size.width / 12).round().clamp(24, 64);
    final fill = Paint();
    final outline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    for (var i = 0; i < count; i++) {
      final x = random.nextDouble() * size.width;
      final phase = random.nextDouble();
      final radius = 1.6 + random.nextDouble() * 2.4;
      final opacity = .6 + random.nextDouble() * .3;
      final speed = i.isEven ? 1 : 2;
      final y = ((phase + progress.value * speed) % 1) * (size.height + 16) - 8;
      final drift = math.sin((progress.value + phase) * math.pi * 2) * 13;
      final center = Offset(x + drift, y);
      fill.color = Colors.white.withValues(alpha: opacity);
      // White alone disappears on the cream background: an icy edge defines it.
      outline.color = _ice.withValues(alpha: opacity * .75);
      // A few delicate six-branched flakes, amongst the finer snow grains.
      if (i % 4 != 0) {
        canvas.drawCircle(center, radius, fill);
        canvas.drawCircle(center, radius, outline);
      } else {
        final branch = Paint()
          ..color = _ice.withValues(alpha: opacity)
          ..strokeWidth = 1.2
          ..strokeCap = StrokeCap.round;
        for (var axis = 0; axis < 3; axis++) {
          final angle = axis * math.pi / 3 + phase;
          final arm = Offset(math.cos(angle), math.sin(angle)) * (radius + 3);
          canvas.drawLine(center - arm, center + arm, branch);
        }
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SnowPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
