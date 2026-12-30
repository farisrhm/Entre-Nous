import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/shared.dart';
import '../domain/daily_quiz.dart';

String _name(List<QuizParticipant> people, String? id) =>
    people.where((p) => p.id == id).firstOrNull?.name ?? 'Ton amour';

/// Dit clairement s’il faut répondre pour soi ou deviner l’autre.
class QuizRole extends StatelessWidget {
  final DailyQuestion question;
  final List<QuizParticipant> people;
  final String userId;
  const QuizRole({
    super.key,
    required this.question,
    required this.people,
    required this.userId,
  });
  @override
  Widget build(BuildContext context) {
    final other =
        people.where((p) => p.id != userId).firstOrNull?.name ?? 'ton amour';
    final guessing = question.kind == 'about' && question.subject != userId;
    final (title, rule) = switch (question.kind) {
      'about' when guessing => (
        'DEVINE ${other.toUpperCase()}',
        'Choisis la réponse de $other.',
      ),
      'about' => (
        'RÉPONDS POUR TOI',
        'Sois honnête : $other essaie de deviner.',
      ),
      'trivia' => ('CULTURE', 'Un point si l’un de vous deux trouve.'),
      'who' ||
      'choice' => ('TOUS LES DEUX', 'Un point si vous répondez la même chose.'),
      _ => ('TON REGARD À TOI', null),
    };
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: guessing ? Palette.forest : Palette.cream,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: guessing ? Palette.ivory : Palette.forest,
            ),
          ),
        ),
        if (rule != null) ...[
          const SizedBox(height: 10),
          Text(
            rule,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: Palette.brown),
          ),
        ],
      ],
    );
  }
}

/// Les réponses se découvrent une par une, puis le score.
class QuizReveal extends StatefulWidget {
  final DailyQuiz quiz;
  final String userId;
  final bool reduceMotion, startOpen;
  final VoidCallback onFinished;
  const QuizReveal({
    super.key,
    required this.quiz,
    required this.userId,
    required this.onFinished,
    this.reduceMotion = false,
    this.startOpen = false,
  });
  @override
  State<QuizReveal> createState() => _QuizRevealState();
}

class _QuizRevealState extends State<QuizReveal> {
  late int shown = widget.startOpen ? widget.quiz.questions.length + 1 : 1;
  final next = GlobalKey();
  bool get finished => shown > widget.quiz.questions.length;

  void advance() {
    setState(() => shown++);
    if (finished) {
      HapticFeedback.mediumImpact();
      widget.onFinished();
    } else {
      HapticFeedback.selectionClick();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = next.currentContext;
      if (target == null) return;
      Scrollable.ensureVisible(
        target,
        alignment: finished ? 0 : 1,
        duration: widget.reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 350),
        curve: Curves.easeOut,
      );
    });
  }

  static String verdict(int score) => switch (score) {
    5 => 'Télépathie confirmée.',
    4 => 'Vous lisez presque dans vos pensées.',
    3 => 'De bonnes bases, et deux dossiers à rouvrir.',
    2 => 'Il va falloir s’appeler plus longtemps.',
    1 => 'Un point. Il est précieux, gardez-le.',
    _ => 'Zéro. Et si on refaisait connaissance ?',
  };

  @override
  Widget build(BuildContext context) {
    final q = widget.quiz, total = q.questions.length;
    final score = q.score ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (finished)
          Padding(
            key: next,
            padding: const EdgeInsets.only(bottom: 18),
            child: Paper(
              color: Palette.forest,
              child: Column(
                children: [
                  Text(
                    '$score sur $total',
                    style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                      color: Palette.ivory,
                      fontSize: 52,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    verdict(score),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Palette.ivory,
                      fontSize: 16,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: Text(
              'Alors, bien deviné ?',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineLarge,
            ),
          ),
        for (var i = 0; i < total && i < shown; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: TweenAnimationBuilder<double>(
              key: ValueKey(i),
              tween: Tween(begin: widget.reduceMotion ? 1 : 0, end: 1),
              duration: widget.reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 450),
              curve: Curves.easeOutCubic,
              builder: (_, v, child) => Opacity(
                opacity: v,
                child: Transform.translate(
                  offset: Offset(0, 16 * (1 - v)),
                  child: child,
                ),
              ),
              child: _ResultCard(
                question: q.questions[i],
                index: i,
                people: q.participants,
                right: i < q.points!.length && q.points![i],
              ),
            ),
          ),
        if (!finished)
          FilledButton(
            key: next,
            onPressed: advance,
            child: Text(
              shown == total ? 'Voir notre score' : 'Réponse suivante',
            ),
          ),
      ],
    );
  }
}

class _ResultCard extends StatelessWidget {
  final DailyQuestion question;
  final int index;
  final List<QuizParticipant> people;
  final bool right;
  const _ResultCard({
    required this.question,
    required this.index,
    required this.people,
    required this.right,
  });
  @override
  Widget build(BuildContext context) {
    final about = question.kind == 'about', trivia = question.kind == 'trivia';
    final ordered = about
        ? [
            ...people.where((p) => p.id == question.subject),
            ...people.where((p) => p.id != question.subject),
          ]
        : people;
    final guesser = about && ordered.length == 2 ? ordered[1].name : '';
    final result = about
        ? (right ? '$guesser a vu juste' : '$guesser s’est fait avoir')
        : trivia
        ? (right ? 'Bien joué' : 'Personne n’a trouvé')
        : (right ? 'Même réponse' : 'À débattre');
    return Paper(
      color: right ? Palette.cream : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(question.prompt, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          for (final p in ordered)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    !about
                        ? p.name
                        : p.id == question.subject
                        ? '${p.name} a répondu'
                        : '${p.name} avait misé sur',
                    style: const TextStyle(fontSize: 12, color: Palette.brown),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    switch (p.answers?[index]) {
                      final int choice => question.options[choice],
                      null => '—',
                    },
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          if (trivia && question.correct != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                '${right ? '' : 'C’était : ${question.options[question.correct!]}. '}${question.explanation ?? ''}',
                style: const TextStyle(fontSize: 13, height: 1.5),
              ),
            ),
          Row(
            children: [
              Icon(
                right ? Icons.check_circle : Icons.close,
                size: 20,
                color: right ? Palette.forest : Palette.brown,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  right ? '$result · +1' : result,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: right ? Palette.forest : Palette.brown,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class QuizDuelCard extends StatelessWidget {
  final QuizDuel duel;
  final List<QuizParticipant> people;
  const QuizDuelCard({super.key, required this.duel, required this.people});
  @override
  Widget build(BuildContext context) {
    final best = people.map((p) => duel.points[p.id] ?? 0).toList()
      ..sort((a, b) => b - a);
    final leader = best.length < 2 || best[0] == best[1]
        ? 'Égalité parfaite, pour l’instant.'
        : '${_name(people, people.firstWhere((p) => (duel.points[p.id] ?? 0) == best[0]).id)} mène.';
    return Paper(
      child: Column(
        children: [
          Text(
            'Qui connaît le mieux l’autre ?',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              for (final p in people)
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        '${duel.points[p.id] ?? 0}',
                        style: Theme.of(context).textTheme.headlineLarge,
                      ),
                      Text(p.name, style: const TextStyle(fontSize: 13)),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            duel.streak > 1
                ? '$leader ${duel.streak} jours d’affilée à deux.'
                : leader,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: Palette.brown),
          ),
        ],
      ),
    );
  }
}
