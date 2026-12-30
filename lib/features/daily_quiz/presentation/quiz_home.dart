import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/shared.dart';
import '../data/daily_quiz_store.dart';
import '../domain/daily_quiz.dart';
import 'quiz_art.dart';
import 'quiz_play.dart';
import 'quiz_reveal.dart';

String quizDate(String day) =>
    DateFormat('d MMMM yyyy', 'fr').format(DateTime.parse(day));

class QuizHome extends ConsumerStatefulWidget {
  const QuizHome({super.key});
  @override
  ConsumerState<QuizHome> createState() => _QuizHomeState();
}

class _QuizHomeState extends ConsumerState<QuizHome>
    with WidgetsBindingObserver {
  DailyQuiz? quiz;
  String? error;
  bool loading = false;
  Timer? timer;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
    timer = Timer.periodic(const Duration(seconds: 15), (_) {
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
      final q = await ref.read(dailyQuizStoreProvider).get();
      if (mounted) {
        setState(() {
          quiz = q;
          error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Impossible de retrouver votre quiz. Réessaie dans un instant.',
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(dailyQuizStoreProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notre quiz du jour'),
        actions: [
          IconButton(
            tooltip: 'Nos quiz passés',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const QuizHistory()),
            ),
            icon: const Icon(Icons.history),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 18, 24, 32),
            children: [
              const Eyebrow('UNE PAUSE RIEN QU’À NOUS'),
              const SizedBox(height: 14),
              Text(
                'Cinq questions.\nDeux regards.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineLarge,
              ),
              const SizedBox(height: 12),
              const Text(
                'Réponds sur toi, devine l’autre, et comptez les points.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Palette.brown),
              ),
              const SizedBox(height: 18),
              const Center(child: QuizArt()),
              if (quiz case final q?) ...[
                Paper(
                  child: Column(
                    children: [
                      Eyebrow(quizDate(q.day)),
                      const SizedBox(height: 12),
                      Text(
                        q.title,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        '5 questions · environ 2 minutes',
                        style: TextStyle(fontSize: 12),
                      ),
                      const SizedBox(height: 24),
                      QuizPeople(q.participants),
                      const SizedBox(height: 26),
                      FilledButton(
                        onPressed: () async {
                          await Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => QuizPlay(day: q.day),
                            ),
                          );
                          load();
                        },
                        child: Text(
                          q.revealed
                              ? 'Découvrir nos réponses'
                              : q.submitted
                              ? 'Retrouver notre quiz'
                              : q.answers.any((a) => a != null)
                              ? 'Reprendre mon quiz'
                              : 'Jouer mon quiz',
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        q.score != null
                            ? store.seen(q.day)
                                  ? 'Votre score du jour : ${q.score} sur 5'
                                  : 'Votre score vous attend.'
                            : q.revealed
                            ? 'Vos deux regards sont prêts à se rencontrer.'
                            : 'Vos réponses restent secrètes jusqu’à ce que vous ayez tous les deux terminé.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 11,
                          height: 1.6,
                          color: Palette.brown,
                        ),
                      ),
                      if (q.offline)
                        const Padding(
                          padding: EdgeInsets.only(top: 12),
                          child: Text(
                            'Hors connexion · dernier quiz chargé',
                            style: TextStyle(fontSize: 11),
                          ),
                        ),
                    ],
                  ),
                ),
                if (q.duel case final duel? when duel.guesses > 0) ...[
                  const SizedBox(height: 16),
                  QuizDuelCard(duel: duel, people: q.participants),
                ],
                const SizedBox(height: 16),
                TextButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const QuizHistory(),
                    ),
                  ),
                  icon: const Icon(Icons.auto_stories_outlined, size: 19),
                  label: const Text('Nos quiz passés'),
                ),
              ] else if (error == null)
                const Center(child: CircularProgressIndicator()),
              if (error != null) ...[
                Text(error!, textAlign: TextAlign.center),
                TextButton(onPressed: load, child: const Text('Réessayer')),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class QuizHistory extends ConsumerStatefulWidget {
  const QuizHistory({super.key});
  @override
  ConsumerState<QuizHistory> createState() => _QuizHistoryState();
}

class _QuizHistoryState extends ConsumerState<QuizHistory> {
  List<DailyQuiz> days = [];
  int page = 0;
  bool more = false, busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load({bool next = false}) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await ref
          .read(dailyQuizStoreProvider)
          .history(next ? page + 1 : page);
      if (mounted) {
        setState(() {
          if (next) page++;
          days = next ? [...days, ...result.$1] : result.$1;
          more = result.$2;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => error = 'L’historique n’a pas pu être chargé.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Nos rendez-vous passés')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text(
            'Les quiz manqués vous attendent encore.\nChaque jour garde sa place dans votre histoire.',
            style: TextStyle(height: 1.7),
          ),
          const SizedBox(height: 24),
          for (final q in days)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Paper(
                child: InkWell(
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => QuizPlay(day: q.day),
                      ),
                    );
                    page = 0;
                    load();
                  },
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Eyebrow(quizDate(q.day)),
                      const SizedBox(height: 10),
                      Text(
                        q.title,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        q.score != null
                            ? 'Votre score : ${q.score} sur 5'
                            : q.revealed
                            ? 'Vos deux regards à redécouvrir'
                            : q.submitted
                            ? 'Ton partenaire peut encore participer'
                            : 'Un moment à partager',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Palette.brown,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (busy) const Center(child: CircularProgressIndicator()),
          if (error != null) ...[
            Text(error!),
            TextButton(
              onPressed: () => load(next: days.isNotEmpty),
              child: const Text('Réessayer'),
            ),
          ],
          if (more && !busy)
            TextButton(
              onPressed: () => load(next: true),
              child: const Text('Remonter nos jours'),
            ),
        ],
      ),
    ),
  );
}
