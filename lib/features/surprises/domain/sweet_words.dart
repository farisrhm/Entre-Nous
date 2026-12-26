import 'dart:math';

class SweetWord {
  final String text;
  final String asset;
  const SweetWord(this.text, this.asset);
}

/// Only recordings actually included in the asset manifest enter the draw.
abstract final class SweetWords {
  static const calendarIndex =
      2; // 27 December: the third envelope, zero-based.
  static const directory = 'assets/audio/mots_doux/';
  static const catalog = <SweetWord>[
    SweetWord('Te extraño', '${directory}te_extrano.m4a'),
    SweetWord('Tu me manques', '${directory}tu_me_manques.m4a'),
    SweetWord('Te quiero', '${directory}te_quiero.m4a'),
    SweetWord('Je t’aime', '${directory}je_t_aime.m4a'),
    SweetWord('Mi amor', '${directory}mi_amor.m4a'),
    SweetWord('Mi vida', '${directory}mi_vida.m4a'),
    SweetWord('Ma princesse', '${directory}ma_princesse.m4a'),
    SweetWord('Mon amour', '${directory}mon_amour.m4a'),
    SweetWord('Ma future femme', '${directory}ma_future_femme.m4a'),
    SweetWord('Je pense à toi', '${directory}je_pense_a_toi.m4a'),
    SweetWord('Un beso', '${directory}un_beso.m4a'),
    SweetWord('Tu es magnifique', '${directory}tu_es_magnifique.m4a'),
    SweetWord('Je t’embrasse', '${directory}je_t_embrasse.m4a'),
    SweetWord('Te amo', '${directory}te_amo.m4a'),
  ];

  static List<SweetWord> available(Iterable<String> assets) {
    final included = assets.toSet();
    return catalog.where((word) => included.contains(word.asset)).toList();
  }
}

/// A shuffled bag: every available word plays once before a new cycle.
/// The first item of a new cycle cannot repeat the previous cycle's last one.
class SweetWordDraw {
  final Random _random;
  final List<SweetWord> _available;
  final List<SweetWord> _bag = [];
  String? _lastAsset;

  SweetWordDraw(Iterable<SweetWord> words, {Random? random})
    : _random = random ?? Random(),
      _available = {for (final word in words) word.asset: word}.values.toList();

  bool get isEmpty => _available.isEmpty;

  SweetWord? next() {
    if (isEmpty) return null;
    if (_bag.isEmpty) {
      _bag.addAll(_available);
      _bag.shuffle(_random);
      if (_bag.length > 1 && _bag.last.asset == _lastAsset) {
        final index = _random.nextInt(_bag.length - 1);
        final replacement = _bag[index];
        _bag[index] = _bag.last;
        _bag[_bag.length - 1] = replacement;
      }
    }
    final word = _bag.removeLast();
    _lastAsset = word.asset;
    return word;
  }

  /// A corrupt or unplayable recording is not drawn again in this visit.
  void exclude(String asset) {
    _available.removeWhere((word) => word.asset == asset);
    _bag.removeWhere((word) => word.asset == asset);
  }
}
