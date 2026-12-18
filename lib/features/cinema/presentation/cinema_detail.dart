import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/theme.dart';
import '../../../core/application/providers.dart';
import '../domain/cinema.dart';
import '../data/cinema_store.dart';
import 'cinema_style.dart';

Future<void> openCinemaMovie(BuildContext context, CinemaMovie movie) =>
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => CinemaDetail(movie: movie)));

class CinemaDetail extends ConsumerStatefulWidget {
  final CinemaMovie movie;
  const CinemaDetail({super.key, required this.movie});
  @override
  ConsumerState<CinemaDetail> createState() => _CinemaDetailState();
}

class _CinemaDetailState extends ConsumerState<CinemaDetail> {
  late CinemaMovie detail;
  bool busy = false, loading = false;
  String? error;
  int rating = 0;
  bool seeded = false;
  final comment = TextEditingController();
  @override
  void initState() {
    super.initState();
    detail = widget.movie;
    if (detail.addedBy == null) loadDetails();
  }

  Future<void> loadDetails() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final m = await ref.read(cinemaStoreProvider).details(detail.id);
      if (mounted) setState(() => detail = m);
    } catch (e) {
      if (mounted) {
        setState(() => error = e.toString().replaceFirst('Bad state: ', ''));
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  void dispose() {
    comment.dispose();
    super.dispose();
  }

  Future<void> act(Future<void> Function() work, String success) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await work();
      await ref.read(cinemaProvider.notifier).refresh();
      HapticFeedback.lightImpact();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(success)));
      }
    } catch (e) {
      if (mounted) cinemaError(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final collection =
        ref.watch(cinemaProvider).value ?? const CinemaCollection();
    final existing = collection.movies
        .where((m) => m.id == detail.id)
        .firstOrNull;
    final movie = existing ?? detail;
    final store = ref.watch(cinemaStoreProvider);
    final members = ref.watch(repositoryProvider).members;
    String name(String? id) =>
        members.where((m) => m.id == id).firstOrNull?.name ?? 'Nous';
    final reviews = collection.reviews
        .where((r) => r.movie == movie.id)
        .toList();
    if (!seeded) {
      final own = reviews.where((r) => r.user == store.userId).firstOrNull;
      if (own != null) {
        rating = own.rating;
        comment.text = own.comment;
      }
      seeded = true;
    }
    return CinemaShell(
      child: Builder(
        builder: (context) => Scaffold(
          body: CustomScrollView(
            slivers: [
              SliverAppBar(
                expandedHeight: 390,
                pinned: true,
                backgroundColor: CinemaColors.ink,
                flexibleSpace: FlexibleSpaceBar(
                  background: Stack(
                    fit: StackFit.expand,
                    children: [
                      CinemaPoster(movie, backdrop: true),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0xAA0D1915), CinemaColors.ink],
                          ),
                        ),
                      ),
                      Align(
                        alignment: const Alignment(0, .35),
                        child: SizedBox(
                          width: 168,
                          height: 252,
                          child: Hero(
                            tag: 'cinema-${movie.id}',
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: CinemaPoster(movie),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 36),
                sliver: SliverList.list(
                  children: [
                    CinemaKicker(
                      movie.watched
                          ? 'Déjà vécu ensemble'
                          : 'Une histoire à découvrir',
                    ),
                    const SizedBox(height: 12),
                    Text(
                      movie.title,
                      style: Theme.of(context).textTheme.headlineLarge,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      [
                        movie.mediaLabel,
                        movie.year,
                        if (movie.isSeries && movie.seasons != null)
                          "${movie.seasons} saison${movie.seasons == 1 ? '' : 's'}",
                        if (movie.isSeries && movie.episodes != null)
                          "${movie.episodes} épisodes",
                        movie.duration,
                      ].where((s) => s.isNotEmpty).join('  ·  '),
                      style: const TextStyle(color: CinemaColors.muted),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: movie.genres
                          .map(
                            (g) => Chip(
                              label: Text(
                                g,
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                    if (existing != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(
                          'Une envie ajoutée par ${name(movie.addedBy)}',
                          style: const TextStyle(
                            color: CinemaColors.muted,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    const SizedBox(height: 24),
                    Text(
                      movie.overview.isEmpty
                          ? 'Le synopsis de cette histoire n’est pas encore disponible.'
                          : movie.overview,
                      style: const TextStyle(
                        height: 1.75,
                        color: Palette.ivory,
                      ),
                    ),
                    const SizedBox(height: 26),
                    if (loading) const LinearProgressIndicator(),
                    if (error != null) ...[
                      Text(
                        error!,
                        style: const TextStyle(color: CinemaColors.muted),
                      ),
                      TextButton(
                        onPressed: loadDetails,
                        child: const Text('Réessayer'),
                      ),
                    ],
                    if (existing == null)
                      FilledButton.icon(
                        onPressed: busy || loading || error != null
                            ? null
                            : () => act(
                                () => store.add(movie.id),
                                'Ajouté à votre collection.',
                              ),
                        icon: const Icon(Icons.add),
                        label: Text(busy ? 'Ajout…' : 'À regarder ensemble'),
                      )
                    else ...[
                      FilledButton.icon(
                        onPressed: busy || collection.offline
                            ? null
                            : () => act(
                                () => store.watch(movie.id, !movie.watched),
                                movie.watched
                                    ? 'Cette histoire rejoint vos envies.'
                                    : 'Une histoire de plus à partager.',
                              ),
                        icon: Icon(
                          movie.watched
                              ? Icons.check
                              : Icons.check_circle_outline,
                        ),
                        label: Text(
                          busy
                              ? 'Un instant…'
                              : movie.watched
                              ? 'Déjà vu · remettre à voir'
                              : 'Nous l’avons regardé',
                        ),
                      ),
                      if (movie.watched) ...[
                        const SizedBox(height: 34),
                        const CinemaKicker('Nos deux regards'),
                        const SizedBox(height: 12),
                        for (final r in reviews.where(
                          (r) => r.user != store.userId,
                        ))
                          Container(
                            margin: const EdgeInsets.only(bottom: 16),
                            padding: const EdgeInsets.all(18),
                            decoration: BoxDecoration(
                              color: CinemaColors.card,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  name(r.user),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: List.generate(
                                    5,
                                    (i) => Icon(
                                      i < r.rating
                                          ? Icons.star_rounded
                                          : Icons.star_outline_rounded,
                                      color: Palette.gold,
                                      size: 22,
                                    ),
                                  ),
                                ),
                                if (r.comment.isNotEmpty) ...[
                                  const SizedBox(height: 12),
                                  Text(
                                    r.comment,
                                    style: const TextStyle(height: 1.6),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        Text(
                          'Ton avis, ${name(store.userId)}',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          children: List.generate(
                            5,
                            (i) => IconButton(
                              tooltip: '${i + 1} étoile${i > 0 ? 's' : ''}',
                              onPressed: busy
                                  ? null
                                  : () {
                                      HapticFeedback.selectionClick();
                                      setState(() => rating = i + 1);
                                    },
                              icon: Icon(
                                i < rating
                                    ? Icons.star_rounded
                                    : Icons.star_outline_rounded,
                                color: Palette.gold,
                                size: 32,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: comment,
                          maxLength: 1000,
                          minLines: 2,
                          maxLines: 5,
                          enabled: !busy,
                          decoration: const InputDecoration(
                            hintText:
                                'Ce qu’il t’a fait ressentir… (facultatif)',
                          ),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: busy || rating == 0 || collection.offline
                              ? null
                              : () => act(
                                  () => store.review(
                                    movie.id,
                                    rating,
                                    comment.text,
                                  ),
                                  'Ton avis est enregistré.',
                                ),
                          child: const Text('Garder mon avis'),
                        ),
                      ],
                    ],
                    const SizedBox(height: 24),
                    TextButton(
                      onPressed: () => showCinemaCredits(context),
                      child: const Text(
                        'Fiche et visuels : TMDB',
                        style: TextStyle(
                          fontSize: 11,
                          color: CinemaColors.muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
