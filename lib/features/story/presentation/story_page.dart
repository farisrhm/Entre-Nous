import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/application/providers.dart';
import '../../../core/domain/entry.dart';
import '../../../core/widgets/shared.dart';
import '../../../core/widgets/entry_editor.dart';
import '../../../app/theme.dart';
import '../domain/memory_album.dart';
import 'memory_detail_page.dart';
import 'memory_reactions.dart';

class StoryPage extends ConsumerStatefulWidget {
  const StoryPage({super.key});
  @override
  ConsumerState<StoryPage> createState() => _StoryPageState();
}

class _StoryPageState extends ConsumerState<StoryPage> {
  final search = TextEditingController();
  final albumAnchor = GlobalKey();
  String query = '';
  String? year;
  int page = 0;
  static const pageSize = 12;
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  String yearOf(Entry entry) =>
      RegExp(r'\b(?:19|20)\d{2}\b').firstMatch(entry.text('date'))?.group(0) ??
      'Sans date';
  String normalize(String text) {
    var s = text.toLowerCase();
    for (final item in {
      'àâä': 'a',
      'éèêë': 'e',
      'îï': 'i',
      'ôö': 'o',
      'ùûü': 'u',
      'ç': 'c',
    }.entries) {
      for (final char in item.key.split('')) {
        s = s.replaceAll(char, item.value);
      }
    }
    return s;
  }

  void turnPage(int next) {
    setState(() => page = next);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final context = albumAnchor.currentContext;
      if (context != null) {
        Scrollable.ensureVisible(
          context,
          duration:
              ref.read(settingsProvider).reduceMotion ||
                  MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 250),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final entries = (ref.watch(entriesProvider).value ?? <Entry>[])
        // Repositories return insertion order (Supabase: created_at ascending).
        // Reverse it without using the editable date of the memory.
        .where((e) => e.kind == EntryKind.memory)
        .toList()
        .reversed
        .toList();
    final years = entries.map(yearOf).toSet().toList()
      ..sort((a, b) => b.compareTo(a));
    final activeYear = years.contains(year) ? year : null;
    final matching = entries
        .where(
          (e) =>
              (activeYear == null || yearOf(e) == activeYear) &&
              normalize(
                '${e.text('title')} ${e.text('body')} ${e.text('date')}',
              ).contains(normalize(query.trim())),
        )
        .toList();
    final pages = math.max(1, (matching.length / pageSize).ceil()),
        current = page.clamp(0, math.max(0, pages - 1)).toInt();
    final visible = matching.skip(current * pageSize).take(pageSize).toList();
    return PageBody(
      children: [
        const SectionHeading(
          'NOTRE ALBUM',
          'Les instants\nque l’on garde.',
          'Toute notre histoire, à feuilleter du bout des doigts.',
        ),
        Material(
          color: Palette.forest,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 10,
            ),
            leading: const Icon(
              Icons.auto_awesome_outlined,
              color: Palette.gold,
            ),
            title: Text(
              'Notre ciel',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(color: Palette.ivory),
            ),
            subtitle: const Text(
              'Voir notre histoire dans les étoiles',
              style: TextStyle(color: Palette.ivory, fontSize: 12),
            ),
            trailing: const Icon(
              Icons.arrow_forward,
              size: 18,
              color: Palette.gold,
            ),
            onTap: () => context.push('/story/sky'),
          ),
        ),
        const SizedBox(height: 20),
        OutlinedButton.icon(
          onPressed: () => editEntry(
            context,
            Entry(
              id: DateTime.now().microsecondsSinceEpoch.toString(),
              kind: EntryKind.memory,
              fields: const {},
            ),
          ),
          icon: const Icon(Icons.add, size: 18),
          label: const Text('Ajouter un souvenir'),
        ),
        const SizedBox(height: 24),
        Container(
          key: albumAnchor,
          child: TextField(
            controller: search,
            onChanged: (value) => setState(() {
              query = value;
              page = 0;
            }),
            decoration: InputDecoration(
              labelText: 'Retrouver un souvenir',
              hintText: 'Un mot, une date, un lieu…',
              prefixIcon: const Icon(Icons.search, size: 20),
              suffixIcon: query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Effacer la recherche',
                      onPressed: () {
                        search.clear();
                        setState(() {
                          query = '';
                          page = 0;
                        });
                      },
                      icon: const Icon(Icons.close, size: 18),
                    ),
            ),
          ),
        ),
        if (years.length > 1) ...[
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              ChoiceChip(
                label: const Text('Tous nos instants'),
                selected: activeYear == null,
                onSelected: (_) => setState(() {
                  year = null;
                  page = 0;
                }),
              ),
              for (final y in years)
                ChoiceChip(
                  label: Text(y),
                  selected: activeYear == y,
                  onSelected: (_) => setState(() {
                    year = y;
                    page = 0;
                  }),
                ),
            ],
          ),
        ],
        const SizedBox(height: 22),
        Text(
          '${matching.length} souvenir${matching.length == 1 ? '' : 's'}${activeYear == null ? '' : ' · $activeYear'}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 14),
        if (matching.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
            child: Text(
              entries.isEmpty
                  ? 'Nos plus beaux souvenirs attendent leur place ici.'
                  : 'Aucun souvenir ne correspond. Essaie un autre mot ou une autre année.',
              textAlign: TextAlign.center,
            ),
          )
        else
          LayoutBuilder(
            builder: (context, box) {
              final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
              final columns = scale > 1.4 || box.maxWidth < 240
                  ? 1
                  : box.maxWidth > 650
                  ? 3
                  : 2;
              final width = (box.maxWidth - (columns - 1) * 14) / columns;
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: visible.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: 14,
                  mainAxisSpacing: 18,
                  mainAxisExtent: width * 1.08 + 82 * scale,
                ),
                itemBuilder: (context, index) {
                  final entry = visible[index],
                      photos = MemoryAlbum.photosOf(entry);
                  return Semantics(
                    button: true,
                    label: 'Ouvrir le souvenir ${entry.text('title')}',
                    child: Material(
                      color: const Color(0xFFFCF9F3),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(
                          color: Palette.gold.withValues(alpha: .3),
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        key: ValueKey('memory-cover-${entry.id}'),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                MemoryDetailPage(memoryId: entry.id),
                          ),
                        ),
                        onLongPress: () =>
                            showMemoryReactions(context, entry.id),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(
                              height: width * 1.08,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  if (photos.isNotEmpty)
                                    Photo(photos.first)
                                  else
                                    Container(
                                      color: Palette.cream,
                                      child: const Center(
                                        child: Icon(
                                          Icons.auto_stories_outlined,
                                          color: Palette.gold,
                                          size: 32,
                                        ),
                                      ),
                                    ),
                                  if (photos.length > 1)
                                    Positioned(
                                      right: 8,
                                      bottom: 8,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Palette.forest.withValues(
                                            alpha: .85,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            20,
                                          ),
                                        ),
                                        child: Text(
                                          '${photos.length} photos',
                                          style: const TextStyle(
                                            color: Palette.ivory,
                                            fontSize: 10,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  12,
                                  10,
                                  12,
                                  8,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      entry.text('date').isEmpty
                                          ? 'Un instant de nous'
                                          : entry.text('date'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: Palette.forest.withValues(
                                          alpha: .65,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      entry.text('title').isEmpty
                                          ? 'Notre souvenir'
                                          : entry.text('title'),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge
                                          ?.copyWith(
                                            fontSize: 20,
                                            height: 1.05,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        if (pages > 1) ...[
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'Page précédente',
                onPressed: current == 0 ? null : () => turnPage(current - 1),
                icon: const Icon(Icons.chevron_left),
              ),
              Flexible(
                child: Text(
                  'Page ${current + 1} sur $pages',
                  textAlign: TextAlign.center,
                ),
              ),
              IconButton(
                tooltip: 'Page suivante',
                onPressed: current == pages - 1
                    ? null
                    : () => turnPage(current + 1),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        ],
        const SizedBox(height: 32),
        const Eyebrow('23 JANVIER 2027'),
        const SizedBox(height: 8),
        Text(
          'Le premier jour de tous nos lendemains.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge,
        ),
      ],
    );
  }
}
