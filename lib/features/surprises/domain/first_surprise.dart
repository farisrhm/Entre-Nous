abstract final class FirstSurprise {
  // Set the final Netlify HTTPS URL here, or pass
  // --dart-define=SURPRISE_LETTER_URL=https://your-site.netlify.app
  // Changing this build-time setting requires a new application build.
  static const letterUrl = String.fromEnvironment(
    'SURPRISE_LETTER_URL',
    defaultValue: 'https://j-30-alyssa-ma-fiance.netlify.app/',
  );
  static const title = 'Pour toi, mon amour… ❤️';
  static const message =
      'Pour commencer ces trente jours de surprises, j’ai voulu t’offrir '
      'quelques mots qui viennent du cœur.\n\n'
      'Une petite lettre t’attend, rien que pour toi.';

  static Uri? parseUrl(String value) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        !uri.host.contains('.') ||
        uri.userInfo.isNotEmpty) {
      return null;
    }
    return uri;
  }
}
