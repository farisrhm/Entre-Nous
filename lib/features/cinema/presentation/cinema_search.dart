import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/cinema.dart';
import '../data/cinema_store.dart';
import 'cinema_style.dart';
import 'cinema_detail.dart';

class CinemaSearchPage extends ConsumerStatefulWidget {
  const CinemaSearchPage({super.key});
  @override
  ConsumerState<CinemaSearchPage> createState() => _CinemaSearchPageState();
}

class _CinemaSearchPageState extends ConsumerState<CinemaSearchPage> {
  final query = TextEditingController();
  Timer? timer;
  int ticket = 0, page = 1;
  bool busy = false, more = false, series = false;
  String? error;
  List<CinemaMovie> movies = [];
  @override
  void dispose() {
    timer?.cancel();
    query.dispose();
    super.dispose();
  }

  void changed(String value) {
    timer?.cancel();
    ticket++;
    setState(() {
      movies = [];
      error = null;
      more = false;
      busy = value.trim().length >= 2;
    });
    if (value.trim().length >= 2) {
      timer = Timer(const Duration(milliseconds: 400), () => search());
    }
  }

  Future<void> search({bool next = false}) async {
    final q = query.text.trim();
    if (q.length < 2) return;
    final request = ++ticket;
    final target = next ? page + 1 : 1;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await ref
          .read(cinemaStoreProvider)
          .search(q, target, series: series);
      if (!mounted || request != ticket) return;
      setState(() {
        movies = next
            ? [
                ...movies,
                ...result.movies.where(
                  (m) => !movies.any((old) => old.id == m.id),
                ),
              ]
            : result.movies;
        more = result.hasMore;
        page = target;
      });
    } catch (e) {
      if (mounted && request == ticket) {
        setState(() => error = e.toString().replaceFirst('Bad state: ', ''));
      }
    } finally {
      if (mounted && request == ticket) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ids =
        ref.watch(cinemaProvider).value?.movies.map((m) => m.id).toSet() ??
        <int>{};
    return CinemaShell(
      child: Builder(
        builder: (context) => Scaffold(
          appBar: AppBar(
            title: const Text('Une nouvelle envie'),
            actions: [
              IconButton(
                tooltip: 'À propos de TMDB',
                onPressed: () => showCinemaCredits(context),
                icon: const Icon(Icons.info_outline),
              ),
            ],
          ),
          body: SafeArea(
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 8,
                    ),
                    child: SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(
                          value: false,
                          label: Text('Films'),
                          icon: Icon(Icons.movie_outlined),
                        ),
                        ButtonSegment(
                          value: true,
                          label: Text('Séries'),
                          icon: Icon(Icons.tv),
                        ),
                      ],
                      selected: {series},
                      onSelectionChanged: (value) {
                        setState(() => series = value.first);
                        changed(query.text);
                      },
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(22, 12, 22, 22),
                  sliver: SliverToBoxAdapter(
                    child: TextField(
                      controller: query,
                      onChanged: changed,
                      maxLength: 100,
                      autofocus: true,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) {
                        timer?.cancel();
                        search();
                      },
                      decoration: InputDecoration(
                        counterText: '',
                        hintText: series
                            ? 'Le titre d’une série…'
                            : 'Le titre d’un film…',
                        prefixIcon: Icon(Icons.search),
                      ),
                    ),
                  ),
                ),
                if (query.text.trim().length < 2)
                  const SliverToBoxAdapter(
                    child: CinemaEmpty(
                      'Une affiche, une envie.',
                      'Retrouve cette histoire dont vous parliez.\nDeux lettres suffisent pour commencer.',
                    ),
                  ),
                if (error != null)
                  SliverToBoxAdapter(
                    child: CinemaEmpty(
                      'Le catalogue fait une pause.',
                      error!,
                      action: TextButton(
                        onPressed: () => search(next: movies.isNotEmpty),
                        child: const Text('Réessayer'),
                      ),
                    ),
                  ),
                if (!busy &&
                    error == null &&
                    query.text.trim().length >= 2 &&
                    movies.isEmpty)
                  const SliverToBoxAdapter(
                    child: CinemaEmpty(
                      'Pas encore trouvé.',
                      'Essaie le titre original ou quelques mots du titre.',
                    ),
                  ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  sliver: SliverGrid.builder(
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 220,
                          mainAxisSpacing: 22,
                          crossAxisSpacing: 16,
                          childAspectRatio: .53,
                        ),
                    itemCount: movies.length,
                    itemBuilder: (context, i) {
                      final m = movies[i];
                      return InkWell(
                        onTap: () => openCinemaMovie(context, m),
                        borderRadius: BorderRadius.circular(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  Hero(
                                    tag: 'cinema-${m.id}',
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(14),
                                      child: CinemaPoster(m),
                                    ),
                                  ),
                                  if (ids.contains(m.id))
                                    const Positioned(
                                      right: 8,
                                      top: 8,
                                      child: CircleAvatar(
                                        radius: 15,
                                        backgroundColor: CinemaColors.ink,
                                        child: Icon(
                                          Icons.check,
                                          size: 18,
                                          color: CinemaColors.gold,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              m.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                            Text(
                              '${m.mediaLabel} · ${m.year}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: CinemaColors.muted,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: busy
                        ? const Center(child: CircularProgressIndicator())
                        : more
                        ? TextButton(
                            onPressed: () => search(next: true),
                            child: const Text('Voir d’autres titres'),
                          )
                        : const SizedBox.shrink(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
