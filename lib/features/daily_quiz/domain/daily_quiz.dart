class DailyQuestion {
  final String id, prompt, kind;
  final List<String> options;
  final int? correct;
  final String? explanation;
  const DailyQuestion({
    required this.id,
    required this.prompt,
    required this.options,
    this.kind = 'preference',
    this.correct,
    this.explanation,
  });
  factory DailyQuestion.fromJson(Map<String, dynamic> j) => DailyQuestion(
    id: j['id'],
    prompt: j['prompt'],
    options: (j['options'] as List).cast<String>(),
    kind: j['kind'],
    correct: j['correct'],
    explanation: j['explanation'],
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

class DailyQuiz {
  final String day, today, title, id;
  final List<DailyQuestion> questions;
  final List<QuizParticipant> participants;
  final List<int?> answers;
  final int version;
  final bool submitted, revealed, offline;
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
      );
  int score(QuizParticipant person) {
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
