import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../app/theme.dart';
import '../domain/cinema.dart';

abstract final class CinemaColors {
  static const ink = Color(0xFF0D1915),
      card = Color(0xFF1A2B23),
      muted = Color(0xFFB2BDB2),
      gold = Palette.gold;
}

ThemeData cinemaTheme(BuildContext context) => Theme.of(context).copyWith(
  scaffoldBackgroundColor: CinemaColors.ink,
  colorScheme: const ColorScheme.dark(
    primary: Palette.gold,
    onPrimary: CinemaColors.ink,
    secondary: Palette.gold,
    surface: CinemaColors.card,
    onSurface: Palette.ivory,
    error: Color(0xFFFFB4AB),
  ),
  textTheme: Theme.of(
    context,
  ).textTheme.apply(bodyColor: Palette.ivory, displayColor: Palette.ivory),
  appBarTheme: const AppBarTheme(
    backgroundColor: CinemaColors.ink,
    foregroundColor: Palette.ivory,
    surfaceTintColor: Colors.transparent,
    centerTitle: false,
  ),
  inputDecorationTheme: InputDecorationTheme(
    filled: true,
    fillColor: CinemaColors.card,
    hintStyle: const TextStyle(color: CinemaColors.muted),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: BorderSide.none,
    ),
  ),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(
      backgroundColor: Palette.gold,
      foregroundColor: CinemaColors.ink,
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
    ),
  ),
  chipTheme: ChipThemeData(
    backgroundColor: CinemaColors.card,
    selectedColor: Palette.gold,
    labelStyle: const TextStyle(color: Palette.ivory),
    side: BorderSide(color: Palette.gold.withValues(alpha: .25)),
  ),
);

class CinemaShell extends StatelessWidget {
  final Widget child;
  const CinemaShell({super.key, required this.child});
  @override
  Widget build(BuildContext context) =>
      Theme(data: cinemaTheme(context), child: child);
}

class CinemaKicker extends StatelessWidget {
  final String text;
  const CinemaKicker(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: const TextStyle(
      fontSize: 10,
      letterSpacing: 2.4,
      color: Palette.gold,
      fontWeight: FontWeight.w600,
    ),
  );
}

// Do not inherit TMDB's potentially year-long CDN cache-control TTL.
class _PosterFileService extends HttpFileService {
  @override
  Future<FileServiceResponse> get(
    String url, {
    Map<String, String>? headers,
  }) async => _PosterResponse(
    await super.get(url, headers: headers).timeout(const Duration(seconds: 15)),
  );
}

class _PosterResponse implements FileServiceResponse {
  final FileServiceResponse original;
  final DateTime expires = DateTime.now().add(const Duration(days: 30));
  _PosterResponse(this.original);
  @override
  Stream<List<int>> get content =>
      original.content.timeout(const Duration(seconds: 15));
  @override
  int? get contentLength => original.contentLength;
  @override
  int get statusCode => original.statusCode;
  @override
  DateTime get validTill =>
      original.validTill.isBefore(expires) ? original.validTill : expires;
  @override
  String? get eTag => original.eTag;
  @override
  String get fileExtension => original.fileExtension;
}

final cinemaPosterCache = CacheManager(
  Config(
    'cinema-posters-v1',
    stalePeriod: const Duration(days: 30),
    maxNrOfCacheObjects: 180,
    fileService: _PosterFileService(),
  ),
);

class CinemaPoster extends StatelessWidget {
  final CinemaMovie movie;
  final bool backdrop;
  final BoxFit fit;
  const CinemaPoster(
    this.movie, {
    super.key,
    this.backdrop = false,
    this.fit = BoxFit.cover,
  });
  @override
  Widget build(BuildContext context) {
    final path = backdrop ? (movie.backdrop ?? movie.poster) : movie.poster;
    Widget fallback() => DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF30493C), CinemaColors.ink],
        ),
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.movie_outlined, size: 38, color: Palette.gold),
              if (!backdrop) const SizedBox(height: 14),
              if (!backdrop)
                Text(
                  movie.title,
                  textAlign: TextAlign.center,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Cormorant Garamond',
                    fontSize: 24,
                    color: Palette.ivory,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (path == null ||
        !RegExp(r'^/[a-zA-Z0-9_-]+\.(jpg|png|webp)$').hasMatch(path)) {
      return fallback();
    }
    return CachedNetworkImage(
      cacheManager: cinemaPosterCache,
      cacheKey:
          'cinema-${DateTime.now().toUtc().millisecondsSinceEpoch ~/ const Duration(days: 30).inMilliseconds}-${backdrop ? "backdrop" : "poster"}-$path',
      imageUrl: 'https://image.tmdb.org/t/p/${backdrop ? 'w780' : 'w500'}$path',
      fit: fit,
      memCacheWidth: backdrop ? 1000 : 600,
      fadeInDuration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 250),
      placeholder: (_, _) => fallback(),
      errorWidget: (_, _, _) => fallback(),
    );
  }
}

class CinemaEmpty extends StatelessWidget {
  final String title, body;
  final Widget? action;
  const CinemaEmpty(this.title, this.body, {super.key, this.action});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 42, horizontal: 20),
    child: Column(
      children: [
        Container(
          width: 88,
          height: 108,
          decoration: BoxDecoration(
            border: Border.all(color: Palette.gold.withValues(alpha: .45)),
            borderRadius: BorderRadius.circular(18),
            gradient: const LinearGradient(
              colors: [CinemaColors.card, CinemaColors.ink],
            ),
          ),
          child: const Icon(
            Icons.local_movies_outlined,
            color: Palette.gold,
            size: 36,
          ),
        ),
        const SizedBox(height: 24),
        Text(
          title,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 10),
        Text(
          body,
          textAlign: TextAlign.center,
          style: const TextStyle(color: CinemaColors.muted, height: 1.6),
        ),
        if (action != null) ...[const SizedBox(height: 22), action!],
      ],
    ),
  );
}

Future<void> showCinemaCredits(
  BuildContext context,
) => showModalBottomSheet<void>(
  context: context,
  backgroundColor: CinemaColors.card,
  showDragHandle: true,
  builder: (c) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(26, 12, 26, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CinemaKicker('Derrière les affiches'),
          const SizedBox(height: 18),
          SvgPicture.asset('assets/cinema/tmdb.svg', width: 110),
          const SizedBox(height: 22),
          const Text(
            'Les fiches et les images de films et séries sont fournies par TMDB.',
            style: TextStyle(color: Palette.ivory, height: 1.6),
          ),
          const SizedBox(height: 12),
          const Text(
            'This product uses the TMDB API but is not endorsed or certified by TMDB.',
            style: TextStyle(
              color: CinemaColors.muted,
              fontSize: 12,
              height: 1.5,
            ),
          ),
          TextButton(
            onPressed: () => launchUrl(
              Uri.parse('https://www.themoviedb.org'),
              mode: LaunchMode.externalApplication,
            ),
            child: const Text('Découvrir TMDB'),
          ),
        ],
      ),
    ),
  ),
);
void cinemaError(BuildContext context, Object error) {
  final text = error.toString().replaceFirst('Bad state: ', '');
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        text.contains('Exception')
            ? 'Impossible de synchroniser ce changement. Réessaie.'
            : text,
      ),
    ),
  );
}
