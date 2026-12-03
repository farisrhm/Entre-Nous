import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../app/theme.dart';
import '../../../core/application/providers.dart';
import '../data/sign_store.dart';
import '../domain/little_sign.dart';
import 'sign_paper.dart';
import 'sign_editor.dart';

String signName(WidgetRef ref, String id) =>
    ref
        .read(repositoryProvider)
        .members
        .where((m) => m.id == id)
        .firstOrNull
        ?.name ??
    'Toi';

class SignsPage extends ConsumerStatefulWidget {
  const SignsPage({super.key});
  @override
  ConsumerState<SignsPage> createState() => _SignsPageState();
}

class _SignsPageState extends ConsumerState<SignsPage>
    with WidgetsBindingObserver {
  List<LittleSign> signs = [];
  Set<String> favorites = {};
  bool onlyFavorites = false, loading = true;
  String? error;
  int page = 0, request = 0;
  Timer? timer;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(load());
    timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (ModalRoute.of(context)?.isCurrent == true &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        unawaited(load(quiet: true));
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(load(quiet: true));
  }

  Future<void> load({bool quiet = false}) async {
    final ticket = ++request;
    if (!quiet) setState(() => loading = true);
    try {
      final store = ref.read(signStoreProvider);
      final rows = await store.list(page, favorites: onlyFavorites);
      final favs = await store.favoriteIds();
      if (mounted && ticket == request) {
        setState(() {
          signs = rows;
          favorites = favs;
          loading = false;
          error = null;
        });
      }
    } catch (_) {
      if (mounted && ticket == request) {
        setState(() {
          loading = false;
          error =
              'Nos signes n’ont pas pu être actualisés. Tes dessins restent conservés.';
        });
      }
    }
  }

  Future<void> open(LittleSign sign) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => SignDetailPage(id: sign.id)),
    );
    if (mounted) await load();
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(signStoreProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Nos petits signes')),
      body: RefreshIndicator(
        onRefresh: load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 32),
          children: [
            const Text(
              'NOTRE LANGAGE SECRET',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 10,
                letterSpacing: 2.5,
                color: Palette.forest,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Un geste de toi.\nUn peu de nous.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineLarge,
            ),
            const SizedBox(height: 12),
            const Text(
              'Il y a des choses que nos mains\nsavent dire sans un mot.',
              textAlign: TextAlign.center,
              style: TextStyle(height: 1.6),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute<void>(builder: (_) => const SignEditor()),
                );
                if (mounted) await load();
              },
              icon: const Icon(Icons.gesture, size: 20),
              label: Text(
                store.draft(null) == null
                    ? 'Dessiner pour toi'
                    : 'Reprendre mon petit signe',
              ),
            ),
            if (store.local)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text(
                  'Atelier local : connectez votre espace Supabase pour échanger à deux.',
                  textAlign: TextAlign.center,
                ),
              ),
            const SizedBox(height: 24),
            Wrap(
              spacing: 8,
              children: [
                for (final f in [false, true])
                  ChoiceChip(
                    label: Text(f ? 'Mes précieux' : 'Tous nos signes'),
                    selected: onlyFavorites == f,
                    onSelected: (_) {
                      setState(() {
                        onlyFavorites = f;
                        page = 0;
                      });
                      unawaited(load());
                    },
                  ),
              ],
            ),
            const SizedBox(height: 20),
            if (error != null) ...[
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              TextButton(onPressed: load, child: const Text('Réessayer')),
            ],
            if (loading) const LinearProgressIndicator(minHeight: 2),
            if (!loading && signs.isEmpty && error == null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 30),
                child: Column(
                  children: [
                    SizedBox(
                      width: 170,
                      child: SignPaper(
                        first: SignGesture.empty,
                        child: Center(
                          child: Icon(
                            onlyFavorites
                                ? Icons.bookmark_border
                                : Icons.gesture,
                            size: 42,
                            color: Palette.gold,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      onlyFavorites
                          ? 'Les signes que tu gardes près du cœur.'
                          : 'Votre premier signe commence\nau bout de tes doigts.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ],
                ),
              ),
            LayoutBuilder(
              builder: (context, box) {
                final columns =
                    box.maxWidth < 280 ||
                        MediaQuery.textScalerOf(context).scale(14) > 20
                    ? 1
                    : 2;
                final width = (box.maxWidth - (columns - 1) * 16) / columns;
                return Wrap(
                  spacing: 16,
                  runSpacing: 24,
                  children: [
                    for (final sign in signs)
                      SizedBox(
                        width: width,
                        child: Semantics(
                          button: true,
                          label:
                              'Découvrir le signe de ${signName(ref, sign.sender)}',
                          child: InkWell(
                            borderRadius: BorderRadius.circular(26),
                            onTap: () => open(sign),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Stack(
                                  children: [
                                    SignPaper(
                                      first: sign.gesture,
                                      second: sign.reply,
                                    ),
                                    if (favorites.contains(sign.id))
                                      const Positioned(
                                        right: 16,
                                        top: 16,
                                        child: Icon(
                                          Icons.bookmark,
                                          size: 18,
                                          color: Palette.gold,
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  sign.reply != null
                                      ? 'À deux mains'
                                      : sign.sender == store.userId
                                      ? 'Ton geste pour ${signName(ref, sign.recipient)}'
                                      : 'De ${signName(ref, sign.sender)}',
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                                Text(
                                  DateFormat(
                                    'd MMM · HH:mm',
                                    'fr',
                                  ).format(sign.created.toLocal()),
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Palette.brown,
                                  ),
                                ),
                                if (sign.recipient == store.userId &&
                                    sign.reply == null)
                                  const Padding(
                                    padding: EdgeInsets.only(top: 5),
                                    child: Text(
                                      'À toi de lui répondre',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: signReplyColor,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 24),
            if (page > 0 || signs.length == 12)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    tooltip: 'Page précédente',
                    onPressed: page == 0 || loading
                        ? null
                        : () {
                            setState(() => page--);
                            unawaited(load());
                          },
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Text('Page ${page + 1}'),
                  IconButton(
                    tooltip: 'Page suivante',
                    onPressed: signs.length < 12 || loading
                        ? null
                        : () {
                            setState(() => page++);
                            unawaited(load());
                          },
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class SignDetailPage extends ConsumerStatefulWidget {
  final String id;
  const SignDetailPage({super.key, required this.id});
  @override
  ConsumerState<SignDetailPage> createState() => _SignDetailPageState();
}

class _SignDetailPageState extends ConsumerState<SignDetailPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController player;
  LittleSign? sign;
  String? error;
  bool favorite = false, saving = false;
  Timer? timer;
  bool reduced = false;
  @override
  void initState() {
    super.initState();
    player = AnimationController(vsync: this)
      ..addListener(() => setState(() {}));
    unawaited(load());
    timer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (ModalRoute.of(context)?.isCurrent == true) unawaited(load());
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reduced =
        MediaQuery.disableAnimationsOf(context) ||
        ref.read(settingsProvider).reduceMotion;
    if (reduced) {
      player.stop();
      player.value = 1;
    }
  }

  Future<void> load() async {
    try {
      final store = ref.read(signStoreProvider);
      final fresh = await store.get(widget.id);
      final ids = await store.favoriteIds();
      if (!mounted) return;
      final changed =
          sign == null || (sign!.reply == null && fresh.reply != null);
      setState(() {
        sign = fresh;
        favorite = ids.contains(fresh.id);
        error = null;
      });
      if (changed) {
        player.duration = Duration(
          milliseconds: fresh.duration.clamp(1, 240650),
        );
        if (reduced) {
          player.value = 1;
        } else {
          player.forward(from: 0);
        }
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'Ce signe ne peut pas être chargé pour le moment.',
        );
      }
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = sign;
    return Scaffold(
      appBar: AppBar(title: const Text('Un signe entre nous')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(22),
          children: [
            if (error != null) ...[
              Text(error!),
              TextButton(onPressed: load, child: const Text('Réessayer')),
            ],
            if (s == null && error == null)
              const Center(child: CircularProgressIndicator()),
            if (s != null) ...[
              Text(
                s.reply == null
                    ? 'Un geste, tout près.'
                    : 'Deux gestes.\nUne même tendresse.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineLarge,
              ),
              const SizedBox(height: 12),
              Text(
                '${signName(ref, s.sender)}${s.reply == null ? '' : ' · ${signName(ref, s.recipient)}'}',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: SignPaper(
                  first: s.gesture,
                  second: s.reply,
                  playhead: reduced
                      ? null
                      : (player.value * s.duration).round(),
                ),
              ),
              const SizedBox(height: 20),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 14,
                children: [
                  TextButton.icon(
                    onPressed: () {
                      if (reduced) {
                        setState(() => player.value = 1);
                        return;
                      }
                      if (player.isAnimating) {
                        player.stop();
                        setState(() {});
                      } else if (player.value > 0 && player.value < 1) {
                        player.forward();
                      } else {
                        player.forward(from: 0);
                      }
                    },
                    icon: Icon(
                      player.isAnimating ? Icons.pause : Icons.replay,
                      size: 19,
                    ),
                    label: Text(
                      reduced
                          ? 'Tracé complet'
                          : player.isAnimating
                          ? 'Pause'
                          : 'Rejouer',
                    ),
                  ),
                  TextButton.icon(
                    onPressed: saving
                        ? null
                        : () async {
                            setState(() => saving = true);
                            try {
                              await ref
                                  .read(signStoreProvider)
                                  .favorite(s.id, !favorite);
                              if (mounted) setState(() => favorite = !favorite);
                            } catch (_) {
                              if (mounted) {
                                setState(
                                  () => error =
                                      'Ce favori n’a pas pu être enregistré. Réessaie.',
                                );
                              }
                            } finally {
                              if (mounted) setState(() => saving = false);
                            }
                          },
                    icon: Icon(
                      favorite ? Icons.bookmark : Icons.bookmark_border,
                      size: 19,
                    ),
                    label: Text(favorite ? 'Précieux' : 'Garder'),
                  ),
                ],
              ),
              if (!reduced)
                LinearProgressIndicator(
                  value: player.value,
                  minHeight: 1,
                  backgroundColor: Palette.cream,
                  color: Palette.gold,
                ),
              const SizedBox(height: 24),
              if (s.recipient == ref.read(signStoreProvider).userId &&
                  s.reply == null)
                FilledButton.icon(
                  onPressed: () async {
                    player.stop();
                    await Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => SignEditor(original: s),
                      ),
                    );
                    if (mounted) await load();
                  },
                  icon: const Icon(Icons.gesture),
                  label: const Text('Poser mon geste sur le tien'),
                ),
              const SizedBox(height: 16),
              const Text(
                'Le vert garde le premier geste.\nLa terre rosée accueille sa réponse.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, height: 1.6),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
