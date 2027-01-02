import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../core/application/providers.dart';
import '../../../core/widgets/shared.dart';
import '../data/word_game_store.dart';
import '../domain/word_game.dart';
import 'word_board.dart';

class WordGameCompose extends ConsumerStatefulWidget {
  const WordGameCompose({super.key});
  @override
  ConsumerState<WordGameCompose> createState() => _WordGameComposeState();
}

class _WordGameComposeState extends ConsumerState<WordGameCompose> {
  final word = TextEditingController(), hint = TextEditingController();
  // Le même identifiant à chaque essai : une coupure ne crée pas deux parties.
  final id = WordGameStore.newId();
  bool sending = false;
  String? error;

  @override
  void dispose() {
    word.dispose();
    hint.dispose();
    super.dispose();
  }

  Future<void> send() async {
    final problem = wordProblem(word.text, hint.text);
    if (sending || problem != null) {
      setState(() => error = problem);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      sending = true;
      error = null;
    });
    try {
      final game = await ref
          .read(wordGameStoreProvider)
          .create(id, word.text, hint.text);
      if (!mounted) return;
      ref.invalidate(wordGamesProvider);
      context.pushReplacement('/universe/word-game/${game.id}');
    } on WordGameRefused catch (e) {
      if (mounted) setState(() => error = '${e.message}.');
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Ton mot n’est pas parti. Il est toujours là : réessaie dans un instant.',
        );
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(repositoryProvider);
    final partner =
        repo.members.where((m) => m.id != repo.userId).firstOrNull?.name ??
        'ton amour';
    // Un accent composé à part rejoint sa lettre : il n’a pas de case.
    final preview = spellWord(
      word.text.trim().replaceAll(RegExp('[\u0300-\u036F]'), ''),
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cacher un mot'),
        leading: IconButton(
          tooltip: 'Retour à nos mots',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.canPop()
              ? context.pop()
              : context.go('/universe/word-game'),
        ),
      ),
      body: SafeArea(
        child: PageBody(
          children: [
            const SizedBox(height: 20),
            Text(
              'Quel mot pour $partner ?',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineLarge,
            ),
            const SizedBox(height: 10),
            const Text(
              'Un lieu, un souvenir, un petit nom… Les accents comptent comme des lettres simples.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            TextField(
              controller: word,
              enabled: !sending,
              maxLength: WordGame.maxWord,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Ton mot ou ta courte expression',
              ),
              onChanged: (_) => setState(() => error = null),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: hint,
              enabled: !sending,
              maxLength: WordGame.maxHint,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                labelText: 'Un indice, si tu veux',
              ),
              onChanged: (_) => setState(() => error = null),
            ),
            if (preview.isNotEmpty) ...[
              const SizedBox(height: 14),
              Paper(
                color: Palette.cream,
                child: Column(
                  children: [
                    Eyebrow('Ce que verra $partner'),
                    const SizedBox(height: 18),
                    WordBoard(
                      cells: [
                        for (final c in preview.split(''))
                          isLetter(c) ? null : c,
                      ],
                      faded: (_) => false,
                      still: true,
                    ),
                  ],
                ),
              ),
            ],
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    error!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 22),
            FilledButton(
              onPressed: sending || word.text.trim().isEmpty ? null : send,
              child: Text(sending ? 'En route…' : 'Envoyer le mot'),
            ),
          ],
        ),
      ),
    );
  }
}
