const _accents = {
  'A': 'ÀÂÄÁÃÅ',
  'C': 'Ç',
  'E': 'ÈÉÊË',
  'I': 'ÌÍÎÏ',
  'N': 'Ñ',
  'O': 'ÒÓÔÖÕ',
  'U': 'ÙÚÛÜ',
  'Y': 'ÝŸ',
};

/// « cœur » se joue C O E U R : une case par lettre à trouver.
String spellWord(String word) => word
    .replaceAll('œ', 'oe')
    .replaceAll('Œ', 'OE')
    .replaceAll('æ', 'ae')
    .replaceAll('Æ', 'AE');

/// É, è, ê… comptent comme E. Même règle que `word_game_fold` côté serveur.
String foldWord(String word) {
  final upper = spellWord(word).toUpperCase();
  return upper.split('').map((c) {
    for (final e in _accents.entries) {
      if (e.value.contains(c)) return e.key;
    }
    return c;
  }).join();
}

bool isLetter(String cell) => RegExp(r'^[A-Z]$').hasMatch(foldWord(cell));

/// Ce qui empêche d’envoyer ce mot, ou null. Le serveur vérifie aussi.
String? wordProblem(String word, [String hint = '']) {
  final clean = word.trim(), folded = foldWord(clean);
  if (clean.length > WordGame.maxWord) {
    return 'Choisis un mot un peu plus court.';
  }
  // Un clavier peut composer l’accent à part (e + ´) : le serveur les réunit.
  if (!RegExp(
    r'^[A-Z0-9 \u0300-\u036F’‘.,!?:&\u2010-\u2014'
    "'"
    r'-]*$',
  ).hasMatch(folded)) {
    return 'Seulement des lettres, des chiffres et une ponctuation simple.';
  }
  if (folded.replaceAll(RegExp('[^A-Z]'), '').length < 2) {
    return 'Il faut au moins deux lettres à deviner.';
  }
  final whole = RegExp('(^|[^A-Z])${RegExp.escape(folded)}([^A-Z]|\$)');
  if (whole.hasMatch(foldWord(hint))) {
    return 'Ton indice contient le mot. Garde un peu de mystère !';
  }
  return null;
}

enum WordGameStatus { playing, won, lost }

class WordGame {
  /// Une erreur, un pétale.
  static const chances = 7;
  static const maxWord = 40, maxHint = 80;

  final String id, author, guesser;

  /// Vrai si j’ai écrit ce mot ; l’autre le devine.
  final bool mine;
  final WordGameStatus status;

  /// Null tant que le mot est secret pour moi.
  final String? word, hint;

  /// Une case par caractère ; null pour une lettre encore cachée.
  final List<String?> cells;

  /// Lettres déjà proposées, sans accent, dans l’ordre.
  final List<String> letters;
  final int mistakes;
  final DateTime createdAt;
  const WordGame({
    required this.id,
    required this.author,
    required this.guesser,
    required this.mine,
    required this.status,
    required this.cells,
    required this.letters,
    required this.mistakes,
    required this.createdAt,
    this.word,
    this.hint,
  });
  factory WordGame.fromJson(Map<String, dynamic> j) => WordGame(
    id: j['id'],
    author: j['author'],
    guesser: j['guesser'],
    mine: j['mine'] == true,
    status: WordGameStatus.values.byName(j['status']),
    word: j['word'],
    hint: j['hint'],
    cells: (j['cells'] as List).cast<String?>(),
    letters: (j['letters'] as String).split(''),
    mistakes: j['mistakes'],
    createdAt: DateTime.parse(j['created_at']).toLocal(),
  );

  bool get playing => status == WordGameStatus.playing;
  bool get won => status == WordGameStatus.won;
  int get petals => (chances - mistakes).clamp(0, chances);

  /// La lettre proposée est-elle dans le mot ?
  bool found(String letter) =>
      letters.contains(letter) &&
      cells.any((c) => c != null && foldWord(c) == letter);

  /// La case n’a pas été trouvée en jouant (mot dévoilé, ou vue de l’auteur).
  bool missed(String cell) =>
      isLetter(cell) && !letters.contains(foldWord(cell));
}
