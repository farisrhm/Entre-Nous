/// One daily moment, as the server lets this member see it.
class Moment {
  final DateTime day;
  final String? mine, theirs;

  /// True even while the other photo is still sealed.
  final bool partnerSent;
  const Moment({
    required this.day,
    this.mine,
    this.theirs,
    this.partnerSent = false,
  });

  factory Moment.fromJson(Map<String, dynamic> json) => Moment(
    day: DateTime.parse('${json['day']}T00:00:00Z'),
    mine: json['mine'] as String?,
    theirs: json['theirs'] as String?,
    partnerSent: json['partner_sent'] == true,
  );

  /// The last moment, on the wedding day.
  static final last = DateTime.utc(2027, 1, 23);

  String get id => day.toIso8601String().substring(0, 10);
  bool get revealed => mine != null && theirs != null;
  List<String> get photos => [?mine, ?theirs];

  /// Revealed photos two by two, oldest day first; at most 31 days a film.
  static List<String> filmPhotos(Iterable<Moment> moments) {
    final days = moments.where((m) => m.revealed).toList()
      ..sort((a, b) => a.day.compareTo(b.day));
    return [for (final m in days.take(31)) ...m.photos];
  }
}
