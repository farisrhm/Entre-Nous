/// All editorial content and links for our original film live here.
abstract final class OurFilm {
  static const title = 'Jusqu’à nous';
  static const subtitle = 'Notre premier court-métrage';
  static const authors = 'Un film de Faris & Alyssa';
  static const date = '19 décembre 2026';
  static const poster = 'assets/images/our_film_poster.png';
  static final url = Uri.parse(
    'https://drive.google.com/file/d/1YLseEUp_i2uqi7tK0JpwsdFGkG8L51tm/view?usp=drive_link',
  );
  static const synopsis =
      'Parmi toutes les histoires d’amour, il en est une que je préfère. '
      'De notre première rencontre à ce soir du 19 décembre 2026, voici '
      'l’histoire de deux personnes qui ont choisi d’écrire ensemble la suite de leur vie.';

  // Add only available material here. No placeholder sections are displayed.
  static const extras = <FilmExtra>[];
}

class FilmExtra {
  final String title;
  final Uri url;
  const FilmExtra({required this.title, required this.url});
}
