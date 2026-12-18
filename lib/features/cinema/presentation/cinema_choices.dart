import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/theme.dart';
import '../../../core/application/providers.dart';
import '../domain/cinema.dart';
import '../data/cinema_store.dart';
import 'cinema_style.dart';
import 'cinema_detail.dart';

class CinemaSurprise extends ConsumerStatefulWidget {
  final List<CinemaMovie> movies;
  const CinemaSurprise({super.key, required this.movies});
  @override
  ConsumerState<CinemaSurprise> createState() => _CinemaSurpriseState();
}

class _CinemaSurpriseState extends ConsumerState<CinemaSurprise> {
  final pages = PageController(viewportFraction: .72);
  final random = Random.secure();
  List<CinemaMovie> strip = [];
  CinemaMovie? chosen;
  bool revealed = false, running = false, initialized = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!initialized) {
      initialized = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => play());
    }
  }

  @override
  void dispose() {
    pages.dispose();
    super.dispose();
  }

  Future<void> play() async {
    if (running) return;
    final reduce =
        MediaQuery.disableAnimationsOf(context) ||
        ref.read(settingsProvider).reduceMotion;
    final picked = surpriseMovie(widget.movies, random);
    setState(() {
      running = true;
      revealed = false;
      chosen = picked;
      strip = reduce
          ? [picked]
          : [
              ...List.generate(
                16,
                (_) => widget.movies[random.nextInt(widget.movies.length)],
              ),
              picked,
            ];
    });
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    pages.jumpToPage(0);
    if (!reduce) {
      await pages.animateToPage(
        strip.length - 1,
        duration: const Duration(milliseconds: 3800),
        curve: Curves.easeOutCubic,
      );
    }
    if (mounted) {
      HapticFeedback.mediumImpact();
      setState(() {
        revealed = true;
        running = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => CinemaShell(
    child: Builder(
      builder: (context) => Scaffold(
        appBar: AppBar(title: const Text('Le choix du hasard')),
        body: SafeArea(
          child: ListView(
            children: [
              const SizedBox(height: 20),
              const Center(
                child: CinemaKicker('Ce soir, laissez-vous surprendre'),
              ),
              const SizedBox(height: 14),
              Text(
                revealed
                    ? 'Et si c’était celui-ci ?'
                    : 'Une histoire vous attend…',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 28),
              SizedBox(
                height: MediaQuery.sizeOf(context).height * .43,
                child: PageView.builder(
                  controller: pages,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: strip.length,
                  itemBuilder: (context, i) => AnimatedBuilder(
                    animation: pages,
                    builder: (context, child) {
                      final distance =
                          pages.hasClients && pages.position.haveDimensions
                          ? ((pages.page ?? 0) - i).abs()
                          : 0.0;
                      return Transform.scale(
                        scale: 1 - min(distance * .12, .16),
                        child: child,
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: CinemaPoster(strip[i]),
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(24),
                child: AnimatedOpacity(
                  opacity: revealed ? 1 : 0,
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 500),
                  child: Column(
                    children: [
                      Text(
                        chosen?.title ?? '',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        chosen?.duration ?? '',
                        style: const TextStyle(color: CinemaColors.muted),
                      ),
                      const SizedBox(height: 22),
                      FilledButton(
                        onPressed: revealed
                            ? () => openCinemaMovie(context, chosen!)
                            : null,
                        child: const Text('Découvrir notre choix'),
                      ),
                      TextButton(
                        onPressed: revealed ? play : null,
                        child: const Text('Encore un peu de hasard'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class CinemaTogether extends ConsumerStatefulWidget {
  final String roundId;
  const CinemaTogether({super.key, required this.roundId});
  @override
  ConsumerState<CinemaTogether> createState() => _CinemaTogetherState();
}

class _CinemaTogetherState extends ConsumerState<CinemaTogether>
    with WidgetsBindingObserver {
  Timer? timer;
  CinemaRound? round;
  List<CinemaVote> votes = [];
  String? error;
  bool busy = false, loading = false, celebrated = false;
  double drag = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
    timer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        load();
      }
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) load();
  }

  Future<void> load() async {
    if (loading) return;
    loading = true;
    try {
      final result = await ref.read(cinemaStoreProvider).round(widget.roundId);
      if (!mounted) return;
      setState(() {
        round = result.$1;
        votes = result.$2;
        error = null;
      });
      if (round!.status == 'matched' && !celebrated) {
        celebrated = true;
        HapticFeedback.mediumImpact();
        ref.read(cinemaProvider.notifier).refresh();
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Connexion interrompue. Tes choix envoyés sont conservés.',
        );
      }
    } finally {
      loading = false;
    }
  }

  Future<void> vote(CinemaMovie movie, bool liked) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await ref.read(cinemaStoreProvider).vote(widget.roundId, movie.id, liked);
      HapticFeedback.selectionClick();
      await load();
    } catch (e) {
      if (mounted) cinemaError(context, e);
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          drag = 0;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final collection =
        ref.watch(cinemaProvider).value ?? const CinemaCollection();
    final user = ref.watch(cinemaStoreProvider).userId;
    final answered = votes
        .where((v) => v.user == user)
        .map((v) => v.movie)
        .toSet();
    final remaining = (round?.movies ?? <int>[])
        .where((id) => !answered.contains(id))
        .map((id) => collection.movies.where((m) => m.id == id).firstOrNull)
        .whereType<CinemaMovie>()
        .toList();
    final movie = remaining.firstOrNull;
    final selected = collection.movies
        .where((m) => m.id == round?.selected)
        .firstOrNull;
    final partner =
        ref
            .watch(repositoryProvider)
            .members
            .where((m) => m.id != user)
            .firstOrNull
            ?.name ??
        'ton amour';
    final reduce =
        MediaQuery.disableAnimationsOf(context) ||
        ref.watch(settingsProvider).reduceMotion;
    return CinemaShell(
      child: Builder(
        builder: (context) => Scaffold(
          appBar: AppBar(title: const Text('Deux envies, une histoire')),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
              children: [
                if (error != null)
                  TextButton.icon(
                    onPressed: load,
                    icon: const Icon(Icons.sync),
                    label: Text(error!),
                  ),
                if (round == null && error == null)
                  const Center(child: CircularProgressIndicator()),
                if (round?.status == 'matched' && selected != null) ...[
                  const Center(
                    child: CinemaKicker('Vous avez choisi la même histoire'),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'C’est un oui,\nà deux.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineLarge,
                  ),
                  const SizedBox(height: 26),
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: reduce ? 1 : .86, end: 1),
                    duration: reduce
                        ? Duration.zero
                        : const Duration(milliseconds: 850),
                    curve: Curves.easeOutBack,
                    builder: (context, value, child) =>
                        Transform.scale(scale: value, child: child),
                    child: Center(
                      child: SizedBox(
                        width: 240,
                        height: 360,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            boxShadow: [
                              BoxShadow(
                                color: Palette.gold.withValues(alpha: .2),
                                blurRadius: 40,
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(20),
                            child: CinemaPoster(selected),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Text(
                    selected.title,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: () => openCinemaMovie(context, selected),
                    child: const Text('Voici notre choix'),
                  ),
                ] else if (round?.status == 'closed') ...[
                  CinemaEmpty(
                    'Une nouvelle sélection ?',
                    'Aucune envie commune cette fois-ci, ou votre collection a changé. Rien ne presse.',
                    action: FilledButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Retour à notre collection'),
                    ),
                  ),
                ] else if (round != null) ...[
                  Center(
                    child: CinemaKicker(
                      '${answered.length} / ${round!.movies.length} envies explorées',
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    movie == null
                        ? 'Tes envies sont déposées.'
                        : 'Ça te dit, ce soir ?',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    movie == null
                        ? 'Les choix de $partner vous rapprocheront d’une histoire.'
                        : 'Glisse à droite pour oui, à gauche pour passer.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: CinemaColors.muted,
                      height: 1.6,
                    ),
                  ),
                  const SizedBox(height: 24),
                  if (movie != null) ...[
                    AnimatedSwitcher(
                      duration: reduce
                          ? Duration.zero
                          : const Duration(milliseconds: 280),
                      child: GestureDetector(
                        key: ValueKey(movie.id),
                        onHorizontalDragUpdate: busy
                            ? null
                            : (d) => setState(
                                () => drag = (drag + d.delta.dx).clamp(
                                  -100.0,
                                  100.0,
                                ),
                              ),
                        onHorizontalDragEnd: busy
                            ? null
                            : (_) {
                                if (drag.abs() > 45) {
                                  vote(movie, drag > 0);
                                } else {
                                  setState(() => drag = 0);
                                }
                              },
                        child: Transform.translate(
                          offset: Offset(reduce ? 0 : drag, 0),
                          child: Transform.rotate(
                            angle: reduce ? 0 : drag / 1200,
                            child: Center(
                              child: SizedBox(
                                width: 240,
                                height: 360,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(20),
                                  child: CinemaPoster(movie),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      movie.title,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      movie.duration,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: CinemaColors.muted),
                    ),
                    const SizedBox(height: 22),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: busy ? null : () => vote(movie, false),
                            child: const Text('Pas ce soir'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: busy ? null : () => vote(movie, true),
                            icon: const Icon(Icons.favorite_border, size: 18),
                            label: const Text('Avec toi'),
                          ),
                        ),
                      ],
                    ),
                  ] else
                    const Padding(
                      padding: EdgeInsets.all(34),
                      child: Icon(
                        Icons.favorite_border,
                        color: Palette.gold,
                        size: 64,
                      ),
                    ),
                  const SizedBox(height: 20),
                  Text(
                    '${votes.where((v) => v.user != user).length} choix de $partner reçus',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: CinemaColors.muted,
                      fontSize: 12,
                    ),
                  ),
                  TextButton(
                    onPressed: busy
                        ? null
                        : () async {
                            final yes = await showDialog<bool>(
                              context: context,
                              builder: (c) => AlertDialog(
                                title: const Text(
                                  'Repartir d’une nouvelle sélection ?',
                                ),
                                content: const Text(
                                  'Les choix de cette sélection seront terminés pour vous deux.',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(c, false),
                                    child: const Text('Continuer'),
                                  ),
                                  TextButton(
                                    onPressed: () => Navigator.pop(c, true),
                                    child: const Text('Terminer'),
                                  ),
                                ],
                              ),
                            );
                            if (yes != true) return;
                            try {
                              await ref
                                  .read(cinemaStoreProvider)
                                  .closeRound(widget.roundId);
                              await ref.read(cinemaProvider.notifier).refresh();
                              if (context.mounted) Navigator.pop(context);
                            } catch (e) {
                              if (context.mounted) cinemaError(context, e);
                            }
                          },
                    child: const Text('Recommencer notre sélection'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
