import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../core/application/providers.dart';
import '../../../core/widgets/shared.dart';
import '../data/word_game_store.dart';
import '../domain/word_game.dart';
import 'daisy.dart';
import 'word_board.dart';

/// Une partie : le devineur joue, l’auteur suit, puis les deux voient la fin.
class WordGamePlay extends ConsumerStatefulWidget {
  final String id;
  const WordGamePlay({super.key, required this.id});
  @override
  ConsumerState<WordGamePlay> createState() => _WordGamePlayState();
}

class _WordGamePlayState extends ConsumerState<WordGamePlay>
    with WidgetsBindingObserver {
  WordGame? game;
  String? error, pending;
  bool loading = false, playEnd = false;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
    timer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (game?.playing != false &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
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

  void show(WordGame next) {
    // Une réponse partie plus tôt ne doit pas effacer une lettre plus récente.
    if (!mounted || next.letters.length < (game?.letters.length ?? 0)) return;
    final store = ref.read(wordGameStoreProvider);
    final ended = !next.playing && game?.playing != false;
    setState(() {
      if (ended) playEnd = !store.seen(next.id);
      game = next;
      error = null;
    });
    if (ended) {
      if (playEnd) HapticFeedback.mediumImpact();
      unawaited(store.markSeen(next.id));
      ref.invalidate(wordGamesProvider);
    }
  }

  Future<void> load() async {
    if (loading || pending != null) return;
    loading = true;
    try {
      show(await ref.read(wordGameStoreProvider).get(widget.id));
    } on WordGameRefused catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => error = game == null
              ? 'Impossible de retrouver cette partie. Vérifie ta connexion.'
              : 'Connexion perdue. Ta partie est bien gardée.',
        );
      }
    } finally {
      loading = false;
    }
  }

  Future<void> guess(String letter) async {
    if (pending != null) return;
    HapticFeedback.selectionClick();
    setState(() {
      pending = letter;
      error = null;
    });
    try {
      final before = game!.mistakes;
      final next = await ref
          .read(wordGameStoreProvider)
          .guess(widget.id, letter);
      if (next.mistakes > before) HapticFeedback.lightImpact();
      show(next);
    } on WordGameRefused catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'Le $letter n’est pas parti. Touche-le à nouveau.',
        );
      }
    } finally {
      if (mounted) setState(() => pending = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = game;
    final still =
        MediaQuery.disableAnimationsOf(context) ||
        ref.watch(settingsProvider).reduceMotion;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Le mot mystère'),
        leading: IconButton(
          tooltip: 'Retour à nos mots',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.canPop()
              ? context.pop()
              : context.go('/universe/word-game'),
        ),
      ),
      body: SafeArea(
        child: g == null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: error == null
                      ? const CircularProgressIndicator()
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(error!, textAlign: TextAlign.center),
                            TextButton(
                              onPressed: load,
                              child: const Text('Réessayer'),
                            ),
                          ],
                        ),
                ),
              )
            : SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: g.playing && !g.mine ? 290 : 400,
                            ),
                            child: Daisy(
                              mistakes: g.mistakes,
                              status: g.status,
                              playEnd: playEnd,
                              still: still,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        if (g.playing)
                          Text(
                            daisyWords[g.mistakes.clamp(0, 7)],
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontFamily: 'Cormorant Garamond',
                              fontStyle: FontStyle.italic,
                              fontSize: 21,
                              color: Palette.brown,
                            ),
                          )
                        else
                          _Ending(g),
                        const SizedBox(height: 16),
                        WordBoard(
                          cells: g.cells,
                          faded: g.missed,
                          still: still,
                        ),
                        const SizedBox(height: 16),
                        if (g.hint case final hint?)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 14),
                            child: Text(
                              'Indice : $hint',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        if (error != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Semantics(
                              liveRegion: true,
                              child: Text(
                                error!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: Palette.brown,
                                ),
                              ),
                            ),
                          ),
                        if (g.playing && !g.mine)
                          WordKeyboard(
                            game: g,
                            pending: pending,
                            onLetter: guess,
                          )
                        else
                          _Tries(g),
                        if (!g.playing) _Next(mine: g.mine),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

class _Ending extends StatelessWidget {
  final WordGame game;
  const _Ending(this.game);
  @override
  Widget build(BuildContext context) {
    final g = game;
    final (title, text) = switch ((g.won, g.mine)) {
      (true, false) => (
        'Trouvé, mon amour !',
        g.mistakes == 0
            ? 'Sans perdre un seul pétale. Chapeau.'
            : 'La marguerite refleurit, rien que pour vous.',
      ),
      (true, true) => (
        '${g.guesser} a trouvé ton mot !',
        g.mistakes == 0
            ? 'Sans une seule erreur. Il faudra corser le prochain.'
            : 'Il restait ${g.petals == 1 ? 'un seul pétale' : '${g.petals} pétales'} à la marguerite.',
      ),
      (false, false) => (
        'Chut, elle dort…',
        'La marguerite refleurira au prochain mot. Celui-ci était :',
      ),
      (false, true) => (
        'Ton mot a résisté !',
        '${g.guesser} n’a plus de pétales. Le mot vient de se dévoiler.',
      ),
    };
    return Semantics(
      liveRegion: true,
      child: Column(
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineLarge,
          ),
          const SizedBox(height: 6),
          Text(text, textAlign: TextAlign.center),
        ],
      ),
    );
  }
}

/// Les lettres proposées, pour l’auteur et pour la fin de partie.
class _Tries extends StatelessWidget {
  final WordGame game;
  const _Tries(this.game);
  @override
  Widget build(BuildContext context) {
    final g = game;
    if (g.letters.isEmpty) {
      return Text(
        'Ton mot est bien caché. ${g.guesser} jouera à son rythme, et tu verras ici comment ça se passe.',
        textAlign: TextAlign.center,
      );
    }
    return Column(
      children: [
        Eyebrow(
          g.playing ? '${g.guesser} a déjà essayé' : 'Les lettres proposées',
        ),
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final l in g.letters)
              Semantics(
                label: g.found(l) ? '$l, trouvée' : '$l, absente',
                excludeSemantics: true,
                child: CircleAvatar(
                  radius: 16,
                  backgroundColor: g.found(l) ? Palette.forest : Palette.cream,
                  child: Text(
                    l,
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1,
                      color: g.found(l) ? Palette.ivory : Palette.brown,
                      decoration: g.found(l)
                          ? null
                          : TextDecoration.lineThrough,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _Next extends ConsumerWidget {
  final bool mine;
  const _Next({required this.mine});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final games = ref.watch(wordGamesProvider).value;
    final canWrite =
        games != null && !games.any((other) => other.mine && other.playing);
    return Padding(
      padding: const EdgeInsets.only(top: 26),
      child: canWrite
          ? FilledButton(
              onPressed: () =>
                  context.pushReplacement('/universe/word-game/new'),
              child: Text(
                mine ? 'Cacher un autre mot' : 'À mon tour de cacher un mot',
              ),
            )
          : TextButton(
              onPressed: () => context.canPop()
                  ? context.pop()
                  : context.go('/universe/word-game'),
              child: const Text('Retour à nos mots'),
            ),
    );
  }
}
