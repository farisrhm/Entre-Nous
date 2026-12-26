/// Content prepared remotely for one of the 30 envelopes.
class CalendarSurprise {
  final int day;
  final String title, message;
  final String? link, linkLabel, photo;
  const CalendarSurprise({
    required this.day,
    required this.title,
    this.message = '',
    this.link,
    this.linkLabel,
    this.photo,
  });

  factory CalendarSurprise.fromJson(Map<String, dynamic> json) =>
      CalendarSurprise(
        day: (json['day'] as num).toInt(),
        title: json['title'] as String,
        message: json['message'] as String? ?? '',
        link: json['link'] as String?,
        linkLabel: json['link_label'] as String?,
        photo: json['photo'] as String?,
      );

  Map<String, dynamic> toJson() => {
    'day': day,
    'title': title,
    'message': message,
    'link': link,
    'link_label': linkLabel,
    'photo': photo,
  };

  /// Envelope 1 is 25 December, envelope 30 is 23 January.
  static String dateLabel(int day) => day <= 7
      ? '${24 + day} décembre'
      : '${day == 8 ? '1er' : day - 7} janvier';
}
