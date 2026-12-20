import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../app/theme.dart';
import '../domain/our_film.dart';

const _night = Color(0xFF151210);

class FilmPoster extends StatelessWidget {
  final BoxFit fit;
  const FilmPoster({super.key, this.fit = BoxFit.cover});
  @override
  Widget build(BuildContext context) => Image.asset(
    OurFilm.poster,
    fit: fit,
    alignment: const Alignment(0, -.3),
    excludeFromSemantics: true,
    errorBuilder: (_, _, _) => const ColoredBox(
      color: _night,
      child: Center(
        child: Icon(Icons.movie_outlined, color: Palette.gold, size: 48),
      ),
    ),
  );
}

class OurFilmCard extends StatelessWidget {
  final bool reduceMotion;
  const OurFilmCard({super.key, this.reduceMotion = false});
  @override
  Widget build(BuildContext context) {
    final still = reduceMotion || MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: still ? 1 : 0, end: 1),
      duration: still ? Duration.zero : const Duration(milliseconds: 650),
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 10 * (1 - value)),
          child: child,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Semantics(
              button: true,
              label:
                  '${OurFilm.title}, ${OurFilm.subtitle}, ${OurFilm.date}. Découvrir notre film',
              excludeSemantics: true,
              child: Material(
                color: _night,
                borderRadius: BorderRadius.circular(22),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => context.push('/our-film'),
                  child: Stack(
                    children: [
                      const Positioned.fill(child: FilmPoster()),
                      const Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Color(0x00151210),
                                Color(0x55151210),
                                Color(0xFF151210),
                              ],
                              stops: [0, .45, 1],
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 220),
                            const Text(
                              OurFilm.subtitle,
                              style: TextStyle(
                                color: Palette.cream,
                                fontSize: 13,
                                letterSpacing: 1,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              OurFilm.title,
                              style: Theme.of(context).textTheme.headlineLarge!
                                  .copyWith(color: Palette.ivory),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              OurFilm.date,
                              style: TextStyle(color: Palette.cream),
                            ),
                            const SizedBox(height: 22),
                            const Row(
                              children: [
                                Icon(
                                  Icons.play_circle_outline_rounded,
                                  color: Palette.gold,
                                  size: 34,
                                ),
                                SizedBox(width: 12),
                                Flexible(
                                  child: Text(
                                    'Découvrir notre film',
                                    style: TextStyle(
                                      color: Palette.ivory,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class OurFilmPage extends StatefulWidget {
  /// Injectable for platform-independent error and interaction tests.
  final Future<bool> Function(Uri)? openLink;
  const OurFilmPage({super.key, this.openLink});
  @override
  State<OurFilmPage> createState() => _OurFilmPageState();
}

class _OurFilmPageState extends State<OurFilmPage> {
  bool opening = false;
  Future<void> open(Uri url) async {
    if (opening) return;
    setState(() => opening = true);
    try {
      final success =
          await (widget.openLink?.call(url) ??
                  launchUrl(url, mode: LaunchMode.externalApplication))
              .timeout(const Duration(seconds: 15));
      if (!success) throw StateError('Cannot open external application');
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Impossible d’ouvrir le lien pour le moment. Réessayez dans quelques instants.',
            ),
            action: SnackBarAction(
              label: 'Réessayer',
              onPressed: () => open(url),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => opening = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _night,
    appBar: AppBar(
      backgroundColor: _night,
      foregroundColor: Palette.ivory,
      title: const Text('Notre court-métrage'),
    ),
    body: SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 40),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: const AspectRatio(
                    aspectRatio: 2 / 3,
                    child: FilmPoster(fit: BoxFit.contain),
                  ),
                ),
                const SizedBox(height: 30),
                const Text(
                  OurFilm.subtitle,
                  style: TextStyle(
                    color: Palette.gold,
                    letterSpacing: 1,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  OurFilm.title,
                  style: Theme.of(
                    context,
                  ).textTheme.displayLarge!.copyWith(color: Palette.ivory),
                ),
                const SizedBox(height: 10),
                const Text(
                  OurFilm.authors,
                  style: TextStyle(color: Palette.cream, fontSize: 16),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Notre demande en mariage · ${OurFilm.date}',
                  style: TextStyle(color: Palette.gold, fontSize: 13),
                ),
                const SizedBox(height: 26),
                FilledButton.icon(
                  onPressed: opening ? null : () => open(OurFilm.url),
                  style: FilledButton.styleFrom(
                    backgroundColor: Palette.gold,
                    foregroundColor: _night,
                    disabledBackgroundColor: Palette.cream,
                    disabledForegroundColor: _night,
                  ),
                  icon: opening
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: _night,
                          ),
                        )
                      : const Icon(Icons.play_arrow_rounded),
                  label: Text(opening ? 'Ouverture…' : 'Regarder notre film'),
                ),
                const SizedBox(height: 12),
                const Text(
                  'S’ouvre dans Google Drive ou votre navigateur. Utilisez le compte Google autorisé à voir ce souvenir.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Palette.cream,
                    fontSize: 12,
                    height: 1.6,
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Divider(color: Color(0x40C9AC78)),
                ),
                Text(
                  OurFilm.synopsis,
                  style: Theme.of(context).textTheme.titleLarge!.copyWith(
                    color: Palette.ivory,
                    height: 1.55,
                    fontSize: 26,
                  ),
                ),
                if (OurFilm.extras.isNotEmpty) ...[
                  const SizedBox(height: 32),
                  const Text(
                    'Prolonger ce moment',
                    style: TextStyle(color: Palette.gold),
                  ),
                  for (final extra in OurFilm.extras)
                    TextButton(
                      onPressed: opening ? null : () => open(extra.url),
                      child: Text(
                        extra.title,
                        style: const TextStyle(color: Palette.ivory),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
