import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/shared.dart';
import '../data/sweet_word_player.dart';
import '../domain/sweet_words.dart';

Future<void> showSweetWords(
  BuildContext context, {
  bool reduceMotion = false,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  useSafeArea: true,
  backgroundColor: Palette.ivory,
  builder: (_) => SweetWordsSheet(reduceMotion: reduceMotion),
);

class SweetWordsSheet extends StatefulWidget {
  final Future<List<SweetWord>> Function()? loadWords;
  final SweetWordPlayer? player;
  final Random? random;
  final bool reduceMotion;
  const SweetWordsSheet({
    super.key,
    this.loadWords,
    this.player,
    this.random,
    this.reduceMotion = false,
  });

  @override
  State<SweetWordsSheet> createState() => _SweetWordsSheetState();
}

class _SweetWordsSheetState extends State<SweetWordsSheet>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final SweetWordPlayer _player;
  late final AnimationController _glow;
  SweetWordDraw _draw = SweetWordDraw(const []);
  SweetWord? _current;
  String? _notice;
  bool _loading = true;
  bool _playing = false;
  bool _loadFailed = false;
  bool _background = false;
  int _reveal = 0;

  bool get _reduceMotion =>
      widget.reduceMotion || MediaQuery.disableAnimationsOf(context);

  @override
  void initState() {
    super.initState();
    _player = widget.player ?? LocalSweetWordPlayer();
    _glow = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateAnimation();
  }

  void _updateAnimation() {
    if (_playing && !_background && !_reduceMotion) {
      if (!_glow.isAnimating) _glow.repeat(reverse: true);
    } else {
      _glow.stop();
      _glow.value = 0;
    }
  }

  Future<void> _load() async {
    try {
      final words =
          await (widget.loadWords?.call() ?? loadAvailableSweetWords());
      if (!mounted) return;
      setState(() {
        _draw = SweetWordDraw(words, random: widget.random);
        _loading = false;
        _loadFailed = false;
        _notice = _draw.isEmpty
            ? 'Tes mots doux se préparent encore. Ils t’attendront bientôt ici, avec ma voix.'
            : null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadFailed = true;
        _notice =
            'La boîte n’a pas pu s’ouvrir. Appuie à nouveau pour réessayer.';
      });
    }
  }

  Future<void> _press() async {
    if (_loading || _playing || _background) return;
    if (_loadFailed) {
      setState(() => _loading = true);
      await _load();
      return;
    }
    final word = _draw.next();
    if (word == null) return;
    setState(() {
      _playing = true;
      _current = word;
      _notice = null;
      _reveal++;
    });
    _updateAnimation();
    try {
      await _player.play(word.asset);
    } catch (_) {
      if (!mounted) return;
      _draw.exclude(word.asset);
      setState(() {
        _current = null;
        _notice = _draw.isEmpty
            ? 'Cet enregistrement n’a pas pu être lu. Mes mots reviendront bientôt jusqu’à toi.'
            : 'Ce petit mot n’a pas pu être lu. Appuie pour en découvrir un autre.';
      });
    } finally {
      if (mounted) {
        setState(() => _playing = false);
        _updateAnimation();
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    setState(() => _background = state != AppLifecycleState.resumed);
    if (_background) {
      unawaited(_player.stop().catchError((Object _) {}));
    }
    _updateAnimation();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _glow.dispose();
    unawaited(_player.dispose().catchError((Object _) {}));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final enabled =
        !_loading &&
        !_playing &&
        !_background &&
        (_loadFailed || !_draw.isEmpty);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 36),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Eyebrow('27 décembre · La boîte à mots doux'),
                const SizedBox(height: 18),
                Text(
                  'Des mots, rien que pour toi',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineLarge,
                ),
                const SizedBox(height: 14),
                const Text(
                  'Appuie, et écoute ce que mon cœur a à te dire.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 32),
                AnimatedBuilder(
                  animation: _glow,
                  builder: (context, child) => Transform.scale(
                    scale: 1 + _glow.value * .008,
                    child: CustomPaint(
                      painter: _CoffretPainter(_glow.value, _playing),
                      child: child,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(26, 34, 26, 28),
                    child: Column(
                      children: [
                        const ExcludeSemantics(
                          child: Text(
                            'A & F',
                            style: TextStyle(
                              fontFamily: 'Cormorant Garamond',
                              fontSize: 32,
                              fontStyle: FontStyle.italic,
                              color: Palette.gold,
                            ),
                          ),
                        ),
                        const SizedBox(height: 27),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            key: const ValueKey('sweet-word-button'),
                            onPressed: enabled ? _press : null,
                            style: FilledButton.styleFrom(
                              backgroundColor: Palette.cream,
                              foregroundColor: Palette.forest,
                              disabledBackgroundColor: Palette.cream.withValues(
                                alpha: .8,
                              ),
                              disabledForegroundColor: Palette.forest
                                  .withValues(alpha: .75),
                              minimumSize: const Size(0, 76),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 22,
                              ),
                              side: const BorderSide(color: Palette.gold),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(40),
                              ),
                            ),
                            child: const Text(
                              'Appuie ici ❤️',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 23),
                        ExcludeSemantics(
                          child: AnimatedBuilder(
                            animation: _glow,
                            builder: (_, _) => Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: List.generate(
                                7,
                                (i) => Container(
                                  width: 3,
                                  height: _playing
                                      ? 5 +
                                            (sin(i * .9 + _glow.value * pi) +
                                                    1) *
                                                5
                                      : 4,
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Palette.gold.withValues(
                                      alpha: _playing ? .85 : .45,
                                    ),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 30),
                Semantics(
                  liveRegion: true,
                  child: AnimatedSwitcher(
                    duration: _reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 450),
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0, .08),
                          end: Offset.zero,
                        ).animate(animation),
                        child: child,
                      ),
                    ),
                    child: Text(
                      _current?.text ??
                          (_notice ??
                              (_loading
                                  ? 'La boîte s’éveille…'
                                  : 'Un petit mot attend au creux de cette boîte.')),
                      key: ValueKey(
                        '${_current?.asset}:$_reveal:$_notice:$_loading',
                      ),
                      textAlign: TextAlign.center,
                      style: _current != null
                          ? Theme.of(context).textTheme.headlineLarge?.copyWith(
                              fontStyle: FontStyle.italic,
                            )
                          : Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  _playing
                      ? 'Ma voix, tout près de toi…'
                      : 'Avec tout mon amour, Faris',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Cormorant Garamond',
                    fontSize: 18,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A lacquered forest-green box, inset champagne fillets and brass corners.
class _CoffretPainter extends CustomPainter {
  final double glow;
  final bool playing;
  const _CoffretPainter(this.glow, this.playing);

  @override
  void paint(Canvas canvas, Size size) {
    final body = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(20),
    );
    canvas.drawShadow(
      Path()..addRRect(body),
      Palette.forest.withValues(alpha: .3),
      15,
      false,
    );
    canvas.drawRRect(
      body,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF3A5747), Palette.forest, Color(0xFF182A23)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawRRect(
      body,
      Paint()
        ..color = Palette.gold.withValues(alpha: .7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(10, 10, size.width - 20, size.height - 20),
        const Radius.circular(13),
      ),
      Paint()
        ..color = Palette.gold.withValues(alpha: .32 + glow * .25)
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8,
    );
    canvas.drawLine(
      Offset(12, size.height - 15),
      Offset(size.width - 12, size.height - 15),
      Paint()
        ..color = Colors.black.withValues(alpha: .2)
        ..strokeWidth = 3,
    );
    for (final dx in [18.0, size.width - 18]) {
      for (final dy in [18.0, size.height - 24]) {
        canvas.drawCircle(
          Offset(dx, dy),
          2,
          Paint()..color = Palette.gold.withValues(alpha: .75),
        );
      }
    }
    final motif = Path()
      ..moveTo(size.width / 2, 13)
      ..lineTo(size.width / 2 + 5, 19)
      ..lineTo(size.width / 2, 25)
      ..lineTo(size.width / 2 - 5, 19)
      ..close();
    canvas.drawPath(
      motif,
      Paint()
        ..color = Palette.gold.withValues(alpha: .7)
        ..style = PaintingStyle.stroke,
    );
    if (playing) {
      canvas.drawRRect(
        body,
        Paint()
          ..shader = RadialGradient(
            colors: [
              Palette.gold.withValues(alpha: .03 + glow * .05),
              Colors.transparent,
            ],
          ).createShader(Offset.zero & size),
      );
    }
  }

  @override
  bool shouldRepaint(_CoffretPainter oldDelegate) =>
      oldDelegate.glow != glow || oldDelegate.playing != playing;
}
