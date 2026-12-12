enum ThoughtKind {
  thinking('thinking', 'Je pense à toi', 'Une petite pensée, juste pour toi.'),
  missing('missing', 'Tu me manques', 'Une façon de te dire : tu me manques.'),
  reunion(
    'reunion',
    'Hâte de te retrouver',
    'L’impatience de nous retrouver, tout simplement.',
  ),
  courage(
    'courage',
    'Un peu de courage',
    'Un peu de douceur et de courage pour ta journée.',
  ),
  annoyed('annoyed', 'Tu m’énerves', 'Notre petite façon de nous taquiner.'),
  goodnight('goodnight', 'Bonne nuit', 'Une dernière pensée avant de dormir.');

  final String code, label, description;
  const ThoughtKind(this.code, this.label, this.description);
  static ThoughtKind fromCode(String? code) =>
      values.where((v) => v.code == code).firstOrNull ?? thinking;
}
