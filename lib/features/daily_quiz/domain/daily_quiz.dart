class DailyQuestion {
  final String id, prompt, kind;
  final List<String> options;
  final int? correct;
  final String? explanation;

  /// Personne dont parle la question « about » ; l’autre essaie de deviner.
  final String? subject;
  const DailyQuestion({
    required this.id,
    required this.prompt,
    required this.options,
    this.kind = 'preference',
    this.correct,
    this.explanation,
    this.subject,
  });
  factory DailyQuestion.fromJson(Map<String, dynamic> j) => DailyQuestion(
    id: j['id'],
    prompt: j['prompt'],
    options: (j['options'] as List).cast<String>(),
    kind: j['kind'],
    correct: j['correct'],
    explanation: j['explanation'],
    subject: j['subject'],
  );
}

class QuizParticipant {
  final String id, name;
  final int progress;
  final bool submitted;
  final List<int?>? answers;
  const QuizParticipant(
    this.id,
    this.name,
    this.progress,
    this.submitted,
    this.answers,
  );
  factory QuizParticipant.fromJson(Map<String, dynamic> j) => QuizParticipant(
    j['id'],
    j['name'],
    j['progress'],
    j['submitted'],
    (j['answers'] as List?)?.cast<int?>(),
  );
}

/// Qui connaît le mieux l’autre, depuis le début.
class QuizDuel {
  final Map<String, int> points;
  final int guesses, streak;
  const QuizDuel(this.points, {this.guesses = 0, this.streak = 0});
  factory QuizDuel.fromJson(Map<String, dynamic> j) => QuizDuel(
    Map<String, int>.from(j['points'] as Map? ?? const {}),
    guesses: j['guesses'] ?? 0,
    streak: j['streak'] ?? 0,
  );
}

class DailyQuiz {
  final String day, today, title, id;
  final List<DailyQuestion> questions;
  final List<QuizParticipant> participants;
  final List<int?> answers;
  final int version;
  final bool submitted, revealed, offline;

  /// Un résultat par question, une fois les deux quiz terminés.
  final List<bool>? points;
  final int? score;
  final QuizDuel? duel;
  const DailyQuiz({
    required this.day,
    required this.today,
    required this.title,
    required this.id,
    this.questions = const [],
    this.participants = const [],
    this.answers = const [null, null, null, null, null],
    this.version = 0,
    this.submitted = false,
    this.revealed = false,
    this.offline = false,
    this.points,
    this.score,
    this.duel,
  });
  factory DailyQuiz.fromJson(Map<String, dynamic> j, {bool offline = false}) =>
      DailyQuiz(
        day: j['day'],
        today: j['today'],
        title: j['title'],
        id: j['quiz_id'],
        questions: (j['questions'] as List? ?? [])
            .map((q) => DailyQuestion.fromJson(q))
            .toList(),
        participants: (j['participants'] as List? ?? [])
            .map((p) => QuizParticipant.fromJson(p))
            .toList(),
        answers: (j['own_answers'] as List? ?? [null, null, null, null, null])
            .cast<int?>(),
        version: j['version'] ?? 0,
        submitted: j['submitted'] == true,
        revealed: j['revealed'] == true,
        offline: offline,
        points: (j['points'] as List?)?.map((p) => p == true).toList(),
        score: j['score'],
        duel: j['duel'] == null
            ? null
            : QuizDuel.fromJson(Map<String, dynamic>.from(j['duel'])),
      );
  int triviaScore(QuizParticipant person) {
    var n = 0;
    for (var i = 0; i < questions.length; i++) {
      if (questions[i].kind == 'trivia' &&
          questions[i].correct != null &&
          person.answers?[i] == questions[i].correct) {
        n++;
      }
    }
    return n;
  }
}
