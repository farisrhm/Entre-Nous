import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/shared.dart';
import '../data/word_game_store.dart';
import '../domain/word_game.dart';

class WordGamePage extends ConsumerStatefulWidget {
  const WordGamePage({super.key});
  @override
  ConsumerState<WordGamePage> createState() => _WordGamePageState();
}

class _WordGamePageState extends ConsumerState<WordGamePage>
    with WidgetsBindingObserver {
  Timer? timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        refresh();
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
    if (state == AppLifecycleState.resumed) refresh();
  }

  void refresh() {
    if (mounted) ref.invalidate(wordGamesProvider);
  }

  Future<void> open(String path) async {
    await context.push('/universe/word-game/$path');
    refresh();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(wordGamesProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Le mot mystère'),
        leading: IconButton(
          tooltip: 'Retour à nos jeux',
          icon: const Icon(Icons.arrow_back),
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/universe/games'),
        ),
      ),
      body: SafeArea(
        child: PageBody(
          children: [
            const SectionHeading(
              'UN MOT, SEPT PÉTALES',
              'Devine ce que\nj’ai en tête.',
              'L’un cache un mot, l’autre le retrouve lettre par lettre. Chaque erreur coûte un pétale à la marguerite.',
            ),
            // Une coupure garde la dernière liste à l’écran.
            if (state.hasValue)
              ..._content(state.value)
            else if (state.hasError) ...[
              const Text(
                'Impossible de retrouver vos mots. Vérifie ta connexion.',
                textAlign: TextAlign.center,
              ),
              TextButton(onPressed: refresh, child: const Text('Réessayer')),
            ] else
              const Center(child: CircularProgressIndicator()),
          ],
        ),
      ),
    );
  }

  List<Widget> _content(List<WordGame>? games) {
    if (games == null) {
      return const [
        Paper(
          child: Text(
            'Ce jeu ouvrira très bientôt dans votre espace commun.',
            textAlign: TextAlign.center,
          ),
        ),
      ];
    }
    final toGuess = games.where((g) => g.playing && !g.mine).firstOrNull,
        waiting = games.where((g) => g.playing && g.mine).firstOrNull,
        past = games.where((g) => !g.playing).toList();
    final title = Theme.of(context).textTheme.headlineMedium;
    return [
      if (toGuess != null)
        Paper(
          color: Palette.forest,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${toGuess.author} t’a caché un mot',
                textAlign: TextAlign.center,
                style: title?.copyWith(color: Palette.ivory),
              ),
              const SizedBox(height: 8),
              Text(
                toGuess.letters.isEmpty
                    ? 'Sept pétales t’attendent.'
                    : toGuess.petals == 1
                    ? 'Il te reste un pétale. Courage !'
                    : 'Il te reste ${toGuess.petals} pétales.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Palette.ivory),
              ),
              const SizedBox(height: 20),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Palette.gold,
                  foregroundColor: Palette.forest,
                ),
                onPressed: () => open(toGuess.id),
                child: Text(
                  toGuess.letters.isEmpty ? 'Deviner' : 'Reprendre ma partie',
                ),
              ),
            ],
          ),
        ),
      const SizedBox(height: 18),
      if (waiting == null)
        Paper(
          color: Palette.cream,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'À toi de cacher un mot',
                textAlign: TextAlign.center,
                style: title,
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: () => open('new'),
                child: const Text('Choisir mon mot'),
              ),
            ],
          ),
        )
      else
        _tile(
          waiting,
          '« ${waiting.word} »',
          waiting.letters.isEmpty
              ? '${waiting.guesser} n’a pas encore commencé.'
              : '${waiting.guesser} cherche encore. Pétales restants : ${waiting.petals}.',
          Icons.hourglass_empty,
        ),
      if (past.isNotEmpty) ...[
        const SizedBox(height: 34),
        const Eyebrow('NOS MOTS PASSÉS'),
        const SizedBox(height: 16),
        for (final g in past)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _tile(
              g,
              '« ${g.word} »',
              '${g.mine
                  ? g.won
                        ? '${g.guesser} a trouvé'
                        : 'Ton mot a résisté'
                  : g.won
                  ? 'Tu as trouvé'
                  : 'Le mot t’a résisté'} · ${DateFormat('d MMMM', 'fr').format(g.createdAt)}',
              g.won ? Icons.local_florist_outlined : Icons.bedtime_outlined,
            ),
          ),
      ],
    ];
  }

  Widget _tile(WordGame g, String title, String subtitle, IconData icon) =>
      Paper(
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(icon, color: Palette.forest, size: 26),
          title: Text(title, style: Theme.of(context).textTheme.titleLarge),
          subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
          trailing: const Icon(Icons.arrow_forward, size: 18),
          onTap: () => open(g.id),
        ),
      );
}
