import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/theme.dart';
import '../../../core/application/providers.dart';
import '../../../core/widgets/shared.dart';
import '../domain/daily_quiz.dart';
import '../data/daily_quiz_store.dart';
import 'quiz_art.dart';
import 'quiz_reveal.dart';

class QuizPlay extends ConsumerStatefulWidget {
  final String day;
  const QuizPlay({super.key, required this.day});
  @override
  ConsumerState<QuizPlay> createState() => _QuizPlayState();
}

class _QuizPlayState extends ConsumerState<QuizPlay>
    with WidgetsBindingObserver {
  DailyQuiz? quiz;
  List<int?> answers = List.filled(5, null);
  int index = 0, version = 0;
  bool loading = false,
      initialized = false,
      dirty = false,
      submitting = false,
      conflict = false,
      persisting = false,
      celebrated = false;
  String? error;
  Timer? poll, debounce;
  Future<void>? sending;
  late final DailyQuizStore store;
  @override
  void initState() {
    super.initState();
    store = ref.read(dailyQuizStoreProvider);
    WidgetsBinding.instance.addObserver(this);
    load();
    poll = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!dirty &&
          sending == null &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        load();
      }
    });
  }

  @override
  void dispose() {
    poll?.cancel();
    debounce?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (dirty) {
        flush();
      } else {
        load();
      }
    }
  }

  Future<void> load() async {
    if (loading || sending != null) return;
    loading = true;
    try {
      final q = await store.get(widget.day);
      if (!mounted) return;
      if (!initialized) {
        final draft = store.draft(widget.day);
        answers = draft != null && !q.submitted
            ? (draft['answers'] as List).cast<int?>()
            : List.of(q.answers);
        version = draft != null && !q.submitted
            ? draft['version'] as int
            : q.version;
        dirty = !listEquals(answers, q.answers);
        conflict = !q.offline && dirty && version != q.version;
        if (!dirty) version = q.version;
        index = answers.indexWhere((v) => v == null);
        if (index < 0) index = 4;
        initialized = true;
      } else if (!dirty || q.submitted) {
        answers = List.of(q.answers);
        version = q.version;
        dirty = false;
        conflict = false;
      }
      setState(() {
        quiz = q;
        error = q.offline
            ? 'Hors connexion. Tes choix restent sur ce téléphone.'
            : conflict
            ? 'Une progression plus récente existe sur un autre appareil.'
            : null;
      });
      if (q.submitted) await store.clearDraft(widget.day);
      if (q.revealed && !celebrated) {
        celebrated = true;
        HapticFeedback.mediumImpact();
      }
      if (dirty && !q.offline && !conflict) unawaited(flush());
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Impossible de charger votre quiz. Réessaie.');
      }
    } finally {
      loading = false;
    }
  }

  Future<void> choose(int choice) async {
    if (submitting || persisting || conflict) return;
    HapticFeedback.selectionClick();
    setState(() {
      answers[index] = choice;
      dirty = true;
      persisting = true;
      error = null;
    });
    try {
      await store.putDraft(widget.day, List.of(answers), version);
      debounce?.cancel();
      debounce = Timer(const Duration(milliseconds: 400), () => flush());
    } catch (e) {
      if (mounted) {
        setState(
          () => error =
              'La sauvegarde locale a échoué. Garde cet écran ouvert et réessaie.',
        );
      }
    } finally {
      if (mounted) setState(() => persisting = false);
    }
  }

  Future<void> flush({bool submit = false}) async {
    if (sending != null) {
      await sending;
      if (!submit) return;
    }
    if (conflict || quiz?.submitted == true || (!dirty && !submit)) return;
    final snapshot = List<int?>.of(answers);
    final expected = version;
    final operation = () async {
      try {
        final q = await store.save(
          widget.day,
          snapshot,
          expected,
          submit: submit,
        );
        version = q.version;
        dirty = !listEquals(snapshot, answers);
        if (dirty) {
          await store.putDraft(widget.day, List.of(answers), version);
        } else {
          await store.clearDraft(widget.day);
        }
        if (mounted) {
          setState(() {
            quiz = q;
            error = null;
          });
          if (q.revealed && !celebrated) {
            celebrated = true;
            HapticFeedback.mediumImpact();
          }
        }
      } catch (e) {
        if (mounted) {
          setState(() {
            conflict = e.toString().contains('plus récente');
            error = conflict
                ? 'Une progression plus récente existe sur un autre appareil.'
                : 'Tes choix sont conservés sur ce téléphone. Reconnecte-toi pour les envoyer.';
          });
        }
      }
    }();
    sending = operation;
    await operation;
    sending = null;
    if (mounted && dirty && error == null && !submit) {
      debounce?.cancel();
      debounce = Timer(const Duration(milliseconds: 400), () => flush());
    }
  }

  Future<void> finish() async {
    if (submitting || answers.contains(null) || conflict) return;
    debounce?.cancel();
    setState(() => submitting = true);
    await flush(submit: true);
    if (mounted) setState(() => submitting = false);
  }

  Future<void> recover() async {
    final q = await store.get(widget.day);
    if (!mounted) return;
    if (q.offline) {
      setState(
        () => error =
            'Reconnecte-toi pour récupérer la progression synchronisée.',
      );
      return;
    }
    await store.clearDraft(widget.day);
    if (!mounted) return;
    setState(() {
      quiz = q;
      answers = List.of(q.answers);
      version = q.version;
      dirty = false;
      conflict = false;
      error = null;
      index = answers.indexWhere((a) => a == null);
      if (index < 0) index = 4;
    });
  }

  @override
  Widget build(BuildContext context) {
    final q = quiz;
    final reduce =
        MediaQuery.disableAnimationsOf(context) ||
        ref.watch(settingsProvider).reduceMotion;
    return Scaffold(
      appBar: AppBar(title: Text(q?.title ?? 'Notre quiz')),
      body: SafeArea(
        child: q == null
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
            : ListView(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
                children: [
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 18),
                      child: Paper(
                        child: Column(
                          children: [
                            Text(
                              error!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 12, height: 1.6),
                            ),
                            TextButton(
                              onPressed: conflict
                                  ? recover
                                  : () => dirty ? flush() : load(),
                              child: Text(
                                conflict
                                    ? 'Reprendre la version synchronisée'
                                    : 'Réessayer',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (q.revealed && q.points != null)
                    QuizReveal(
                      quiz: q,
                      userId: store.userId,
                      reduceMotion: reduce,
                      startOpen: store.seen(q.day),
                      onFinished: () => store.markSeen(q.day),
                    )
                  else if (q.revealed) ...[
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: reduce ? 1 : .9, end: 1),
                      duration: reduce
                          ? Duration.zero
                          : const Duration(milliseconds: 750),
                      curve: Curves.easeOutBack,
                      builder: (c, v, child) =>
                          Transform.scale(scale: v, child: child),
                      child: const Center(child: QuizArt(progress: 1)),
                    ),
                    const Eyebrow('NOS DEUX REGARDS SE RENCONTRENT'),
                    const SizedBox(height: 14),
                    Text(
                      'Et toi, tu as choisi…',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineLarge,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'De quoi sourire, se surprendre et en parler.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    if (q.questions.any((x) => x.kind == 'trivia'))
                      Paper(
                        child: Column(
                          children: [
                            const Eyebrow('NOTRE PETIT DÉFI CULTURE'),
                            const SizedBox(height: 14),
                            for (final p in q.participants)
                              Text(
                                '${p.name} · ${q.triviaScore(p)} / ${q.questions.where((x) => x.kind == 'trivia').length}',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                          ],
                        ),
                      ),
                    for (var i = 0; i < q.questions.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(top: 18),
                        child: _AnswerReveal(
                          question: q.questions[i],
                          index: i,
                          people: q.participants,
                        ),
                      ),
                  ] else if (q.submitted) ...[
                    const Center(child: QuizArt(progress: 1)),
                    const Eyebrow('TON PETIT SECRET EST BIEN GARDÉ'),
                    const SizedBox(height: 16),
                    Text(
                      'Il ne manque\nplus qu’un regard.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineLarge,
                    ),
                    const SizedBox(height: 18),
                    Text(
                      '${q.participants.where((p) => p.id == store.userId).firstOrNull?.name ?? 'Tu'} a terminé son quiz. Les réponses n’attendent plus que ${q.participants.where((p) => p.id != store.userId).firstOrNull?.name ?? 'ton amour'} !',
                      textAlign: TextAlign.center,
                      style: const TextStyle(height: 1.7),
                    ),
                    const SizedBox(height: 28),
                    QuizPeople(q.participants),
                    const SizedBox(height: 24),
                    const Text(
                      'Les bonnes devinettes et votre score se dévoilent dès la dernière réponse envoyée.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Palette.brown,
                        fontSize: 12,
                        height: 1.6,
                      ),
                    ),
                    TextButton(
                      onPressed: load,
                      child: const Text('Actualiser'),
                    ),
                  ] else ...[
                    Row(
                      children: [
                        Expanded(
                          child: LinearProgressIndicator(
                            value: (index + 1) / 5,
                            color: Palette.gold,
                            backgroundColor: Palette.cream,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Text(
                          '${index + 1} / 5',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                    const SizedBox(height: 30),
                    AnimatedSwitcher(
                      duration: reduce
                          ? Duration.zero
                          : const Duration(milliseconds: 250),
                      child: Column(
                        key: ValueKey(index),
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          QuizRole(
                            question: q.questions[index],
                            people: q.participants,
                            userId: store.userId,
                          ),
                          const SizedBox(height: 18),
                          Text(
                            q.questions[index].prompt,
                            style: Theme.of(context).textTheme.headlineMedium
                                ?.copyWith(fontSize: 32, height: 1.2),
                          ),
                          const SizedBox(height: 28),
                          for (var option = 0; option < 4; option++)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Semantics(
                                selected: answers[index] == option,
                                button: true,
                                child: AnimatedContainer(
                                  duration: reduce
                                      ? Duration.zero
                                      : const Duration(milliseconds: 180),
                                  decoration: BoxDecoration(
                                    color: answers[index] == option
                                        ? Palette.forest
                                        : Colors.white.withValues(alpha: .5),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: answers[index] == option
                                          ? Palette.gold
                                          : Palette.gold.withValues(alpha: .3),
                                    ),
                                    boxShadow: answers[index] == option
                                        ? [
                                            BoxShadow(
                                              color: Palette.forest.withValues(
                                                alpha: .1,
                                              ),
                                              blurRadius: 16,
                                              offset: const Offset(0, 5),
                                            ),
                                          ]
                                        : [],
                                  ),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(20),
                                    onTap: submitting || persisting || conflict
                                        ? null
                                        : () => choose(option),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 18,
                                        vertical: 20,
                                      ),
                                      child: Row(
                                        children: [
                                          Container(
                                            width: 28,
                                            height: 28,
                                            alignment: Alignment.center,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: answers[index] == option
                                                    ? Palette.gold
                                                    : Palette.sage,
                                              ),
                                            ),
                                            child: answers[index] == option
                                                ? const Icon(
                                                    Icons.check,
                                                    size: 16,
                                                    color: Palette.gold,
                                                  )
                                                : Text(
                                                    String.fromCharCode(
                                                      65 + option,
                                                    ),
                                                    style: const TextStyle(
                                                      color: Palette.brown,
                                                      fontSize: 11,
                                                    ),
                                                  ),
                                          ),
                                          const SizedBox(width: 14),
                                          Expanded(
                                            child: Text(
                                              q
                                                  .questions[index]
                                                  .options[option],
                                              style: TextStyle(
                                                color: answers[index] == option
                                                    ? Palette.ivory
                                                    : Palette.forest,
                                                height: 1.4,
                                                fontSize: 15,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        if (index > 0)
                          IconButton(
                            tooltip: 'Question précédente',
                            onPressed: submitting
                                ? null
                                : () => setState(() => index--),
                            icon: const Icon(Icons.arrow_back),
                          ),
                        Expanded(
                          child: FilledButton(
                            onPressed:
                                answers[index] == null ||
                                    submitting ||
                                    persisting ||
                                    conflict
                                ? null
                                : index == 4
                                ? finish
                                : () => setState(() => index++),
                            child: Text(
                              submitting
                                  ? 'Envoi…'
                                  : index == 4
                                  ? 'Garder mes cinq réponses'
                                  : 'La suite',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      dirty
                          ? 'Progression conservée sur ce téléphone.'
                          : 'Ta progression est synchronisée.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 10,
                        color: Palette.brown,
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}

class _AnswerReveal extends StatelessWidget {
  final DailyQuestion question;
  final int index;
  final List<QuizParticipant> people;
  const _AnswerReveal({
    required this.question,
    required this.index,
    required this.people,
  });
  @override
  Widget build(BuildContext context) {
    final same =
        people.length == 2 &&
        people[0].answers?[index] == people[1].answers?[index];
    return Paper(
      color: question.kind == 'preference' && same ? Palette.cream : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Eyebrow('QUESTION ${index + 1}'),
          const SizedBox(height: 12),
          Text(question.prompt, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 20),
          LayoutBuilder(
            builder: (context, c) {
              final children = people.map((p) {
                final choice = p.answers?[index];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.name,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Palette.brown,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      choice == null ? '—' : question.options[choice],
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        height: 1.5,
                      ),
                    ),
                  ],
                );
              }).toList();
              if (c.maxWidth < 240 ||
                  MediaQuery.textScalerOf(context).scale(14) > 20) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final child in children)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: child,
                      ),
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final child in children)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: child,
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          if (question.kind == 'preference')
            Text(
              same
                  ? 'Le même choix, un sourire de plus.'
                  : 'Deux idées à partager.',
              style: const TextStyle(fontSize: 12, color: Palette.brown),
            )
          else if (question.correct != null) ...[
            Text(
              'La bonne réponse : ${question.options[question.correct!]}',
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
            ),
            const SizedBox(height: 8),
            Text(
              question.explanation ?? '',
              style: const TextStyle(fontSize: 12, height: 1.6),
            ),
          ],
        ],
      ),
    );
  }
}
