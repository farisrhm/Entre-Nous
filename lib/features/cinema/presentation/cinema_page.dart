import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/theme.dart';
import '../domain/cinema.dart';
import '../data/cinema_store.dart';
import 'cinema_style.dart';
import 'cinema_search.dart';
import 'cinema_detail.dart';
import 'cinema_choices.dart';

class CinemaPage extends ConsumerStatefulWidget {
  const CinemaPage({super.key});
  @override
  ConsumerState<CinemaPage> createState() => _CinemaPageState();
}

class _CinemaPageState extends ConsumerState<CinemaPage>
    with WidgetsBindingObserver {
  Timer? timer;
  String query = '';
  String? genre;
  bool? series;
  int? maxMinutes;
  CinemaStatus status = CinemaStatus.toWatch;
  bool starting = false;
  String? pendingRound;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    timer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        ref.read(cinemaProvider.notifier).refresh();
      }
    });
    unawaited(
      ref
          .read(cinemaStoreProvider)
          .refreshMetadata()
          .then((_) {
            if (mounted) ref.read(cinemaProvider.notifier).refresh();
          })
          .catchError((Object _) {}),
    );
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(cinemaProvider.notifier).refresh();
    }
  }

  void search(BuildContext context) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const CinemaSearchPage()));
  Future<void> together(
    BuildContext context,
    List<CinemaMovie> candidates,
  ) async {
    if (starting) return;
    setState(() => starting = true);
    pendingRound ??= cinemaRoundId();
    try {
      final id = await ref
          .read(cinemaStoreProvider)
          .startRound(
            pendingRound!,
            candidates.map((m) => m.id).take(500).toList(),
          );
      pendingRound = null;
      if (!context.mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => CinemaTogether(roundId: id)),
      );
      await ref.read(cinemaProvider.notifier).refresh();
    } catch (e) {
      if (context.mounted) cinemaError(context, e);
    } finally {
      if (mounted) setState(() => starting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(cinemaProvider);
    final data = state.value ?? const CinemaCollection();
    final filtered = CinemaFilter(
      query: query,
      genre: genre,
      series: series,
      maxMinutes: maxMinutes,
      status: status,
    ).apply(data.movies);
    final candidates = CinemaFilter(
      query: query,
      genre: genre,
      series: series,
      maxMinutes: maxMinutes,
    ).apply(data.movies);
    final genres = data.movies.expand((m) => m.genres).toSet().toList()..sort();
    final feature = filtered.firstOrNull;
    final matched = data.movies
        .where((m) => m.id == data.round?.selected && !m.watched)
        .firstOrNull;
    return CinemaShell(
      child: Builder(
        builder: (context) => Scaffold(
          appBar: AppBar(
            title: const Text('Notre cinéma'),
            actions: [
              IconButton(
                tooltip: 'Ajouter un film ou une série',
                onPressed: () => search(context),
                icon: const Icon(Icons.add),
              ),
              IconButton(
                tooltip: 'À propos de TMDB',
                onPressed: () => showCinemaCredits(context),
                icon: const Icon(Icons.info_outline, size: 21),
              ),
            ],
          ),
          body: SafeArea(
            child: RefreshIndicator(
              onRefresh: () => ref.read(cinemaProvider.notifier).refresh(),
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(24, 12, 24, 26),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const CinemaKicker('Deux places. Mille histoires.'),
                          const SizedBox(height: 12),
                          Text(
                            'Le monde attendra.\nCe soir, c’est nous.',
                            style: Theme.of(
                              context,
                            ).textTheme.headlineLarge?.copyWith(fontSize: 38),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            '${data.movies.where((m) => !m.watched).length} envies à partager  ·  ${data.movies.where((m) => m.watched).length} histoires déjà vécues',
                            style: const TextStyle(
                              color: CinemaColors.muted,
                              fontSize: 12,
                            ),
                          ),
                          if (data.offline) ...[
                            const SizedBox(height: 12),
                            const Text(
                              'Votre collection hors connexion. Actualise pour choisir ou ajouter un titre.',
                              style: TextStyle(
                                color: Palette.gold,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (state.isLoading && state.value == null)
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.all(30),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    ),
                  if (state.hasError && state.value == null)
                    SliverToBoxAdapter(
                      child: CinemaEmpty(
                        'La salle se prépare.',
                        'Impossible de charger votre collection pour le moment.',
                        action: TextButton(
                          onPressed: () => ref.invalidate(cinemaProvider),
                          child: const Text('Réessayer'),
                        ),
                      ),
                    ),
                  if (feature != null)
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      sliver: SliverToBoxAdapter(
                        child: Semantics(
                          button: true,
                          label: 'Découvrir ${feature.title}',
                          child: InkWell(
                            onTap: () => openCinemaMovie(context, feature),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(26),
                              child: SizedBox(
                                height: 265,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    CinemaPoster(feature, backdrop: true),
                                    const DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [
                                            Colors.transparent,
                                            Color(0xF20D1915),
                                          ],
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      bottom: 22,
                                      left: 22,
                                      right: 22,
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const CinemaKicker(
                                            'Dans notre collection',
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            feature.title,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(
                                              context,
                                            ).textTheme.headlineMedium,
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            '${feature.mediaLabel} · ${feature.year}  ·  ${feature.duration}',
                                            style: const TextStyle(
                                              color: CinemaColors.muted,
                                              fontSize: 12,
                                            ),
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
                  if (data.movies.isNotEmpty)
                    SliverPadding(
                      padding: const EdgeInsets.all(24),
                      sliver: SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'On regarde quoi ce soir ?',
                              style: Theme.of(context).textTheme.headlineMedium,
                            ),
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                Expanded(
                                  child: _ChoiceCard(
                                    icon: Icons.auto_awesome_outlined,
                                    title: 'Surprends-nous',
                                    subtitle: 'Le hasard fait son cinéma.',
                                    onTap: candidates.isEmpty
                                        ? null
                                        : () => Navigator.of(context).push(
                                            MaterialPageRoute<void>(
                                              builder: (_) => CinemaSurprise(
                                                movies: candidates,
                                              ),
                                            ),
                                          ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _ChoiceCard(
                                    icon: Icons.favorite_border,
                                    title: starting
                                        ? 'Un instant…'
                                        : 'Choisir à deux',
                                    subtitle: data.round?.status == 'active'
                                        ? 'Votre sélection vous attend.'
                                        : 'Deux envies, un même oui.',
                                    onTap:
                                        starting ||
                                            data.offline ||
                                            candidates.isEmpty
                                        ? null
                                        : () => together(context, candidates),
                                  ),
                                ),
                              ],
                            ),
                            if (matched != null) ...[
                              const SizedBox(height: 16),
                              TextButton.icon(
                                onPressed: () =>
                                    openCinemaMovie(context, matched),
                                icon: const Icon(Icons.favorite, size: 16),
                                label: Text(
                                  'Votre envie commune : ${matched.title}',
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  if (data.movies.isEmpty &&
                      !state.isLoading &&
                      !state.hasError)
                    SliverToBoxAdapter(
                      child: CinemaEmpty(
                        'Votre salle, vos histoires.',
                        'Un film, une série dont vous parliez, une affiche qui vous intrigue…\nGardez vos envies au même endroit.',
                        action: FilledButton.icon(
                          onPressed: () => search(context),
                          icon: const Icon(Icons.add),
                          label: const Text('Notre première envie'),
                        ),
                      ),
                    ),
                  if (data.movies.isNotEmpty) ...[
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
                      sliver: SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            TextField(
                              onChanged: (value) =>
                                  setState(() => query = value),
                              decoration: const InputDecoration(
                                hintText: 'Retrouver une envie chez nous',
                                prefixIcon: Icon(Icons.search),
                              ),
                            ),
                            const SizedBox(height: 14),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: List.generate(
                                CinemaStatus.values.length,
                                (i) => ChoiceChip(
                                  label: Text(
                                    ['À voir', 'Déjà vus', 'Tous'][i],
                                    style: TextStyle(
                                      color: status == CinemaStatus.values[i]
                                          ? CinemaColors.ink
                                          : Palette.ivory,
                                    ),
                                  ),
                                  selected: status == CinemaStatus.values[i],
                                  onSelected: (_) => setState(
                                    () => status = CinemaStatus.values[i],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 12,
                              children: [
                                DropdownButton<bool>(
                                  value: series,
                                  hint: const Text('Films et séries'),
                                  dropdownColor: CinemaColors.card,
                                  items: const [
                                    DropdownMenuItem<bool>(
                                      value: null,
                                      child: Text('Films et séries'),
                                    ),
                                    DropdownMenuItem(
                                      value: false,
                                      child: Text('Films'),
                                    ),
                                    DropdownMenuItem(
                                      value: true,
                                      child: Text('Séries'),
                                    ),
                                  ],
                                  onChanged: (v) => setState(() => series = v),
                                ),
                                DropdownButton<String>(
                                  value: genres.contains(genre) ? genre : null,
                                  hint: const Text('Tous les genres'),
                                  dropdownColor: CinemaColors.card,
                                  items: [
                                    const DropdownMenuItem<String>(
                                      value: null,
                                      child: Text('Tous les genres'),
                                    ),
                                    ...genres.map(
                                      (g) => DropdownMenuItem(
                                        value: g,
                                        child: Text(g),
                                      ),
                                    ),
                                  ],
                                  onChanged: (v) => setState(() => genre = v),
                                ),
                                DropdownButton<int>(
                                  value: maxMinutes,
                                  hint: const Text('Toute durée'),
                                  dropdownColor: CinemaColors.card,
                                  items: const [
                                    DropdownMenuItem<int>(
                                      value: null,
                                      child: Text('Toute durée'),
                                    ),
                                    DropdownMenuItem(
                                      value: 90,
                                      child: Text('Moins de 1h30'),
                                    ),
                                    DropdownMenuItem(
                                      value: 120,
                                      child: Text('Jusqu’à 2h'),
                                    ),
                                  ],
                                  onChanged: (v) =>
                                      setState(() => maxMinutes = v),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (filtered.isEmpty)
                      const SliverToBoxAdapter(
                        child: CinemaEmpty(
                          'Une autre envie ?',
                          'Aucun titre ne correspond à ces filtres.',
                        ),
                      ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
                      sliver: SliverGrid.builder(
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 230,
                              crossAxisSpacing: 16,
                              mainAxisSpacing: 22,
                              childAspectRatio: .53,
                            ),
                        itemCount: filtered.length,
                        itemBuilder: (context, i) {
                          final movie = filtered[i];
                          return Semantics(
                            button: true,
                            label: movie.title,
                            child: InkWell(
                              onTap: () => openCinemaMovie(context, movie),
                              borderRadius: BorderRadius.circular(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Hero(
                                      tag: 'cinema-${movie.id}',
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(16),
                                        child: Stack(
                                          fit: StackFit.expand,
                                          children: [
                                            CinemaPoster(movie),
                                            if (movie.watched)
                                              const Positioned(
                                                top: 10,
                                                right: 10,
                                                child: CircleAvatar(
                                                  radius: 15,
                                                  backgroundColor:
                                                      CinemaColors.ink,
                                                  child: Icon(
                                                    Icons.check,
                                                    size: 18,
                                                    color: Palette.gold,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    movie.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${movie.mediaLabel} · ${movie.year} · ${movie.duration}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: CinemaColors.muted,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 24),
                      child: Center(
                        child: TextButton(
                          onPressed: () => showCinemaCredits(context),
                          child: const Text(
                            'À propos · Données et images TMDB',
                            style: TextStyle(
                              color: CinemaColors.muted,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChoiceCard extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  final VoidCallback? onTap;
  const _ChoiceCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
  });
  @override
  Widget build(BuildContext context) => Material(
    color: CinemaColors.card,
    borderRadius: BorderRadius.circular(20),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              icon,
              color: onTap == null ? CinemaColors.muted : Palette.gold,
              size: 26,
            ),
            const SizedBox(height: 18),
            Text(
              title,
              style: const TextStyle(
                fontFamily: 'Cormorant Garamond',
                fontSize: 24,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              style: const TextStyle(
                color: CinemaColors.muted,
                fontSize: 11,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
