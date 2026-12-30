import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../core/application/providers.dart';
import '../../../core/domain/entry.dart';
import '../../../core/widgets/shared.dart';
import '../domain/together_space.dart';
import 'together_page.dart';

class UniverseSpaces extends ConsumerWidget {
  const UniverseSpaces({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(entriesProvider).value ?? <Entry>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Eyebrow('CE QUI NOUS RAPPROCHE'),
        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Paper(
            color: Palette.forest,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(
                Icons.photo_camera_outlined,
                color: Palette.gold,
                size: 30,
              ),
              title: Text(
                'L’instant de nous',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(color: Palette.ivory),
              ),
              subtitle: const Text(
                'Une heure surprise. Deux regards.',
                style: TextStyle(color: Palette.ivory, fontSize: 12),
              ),
              trailing: const Icon(
                Icons.arrow_forward,
                color: Palette.gold,
                size: 18,
              ),
              onTap: () => context.push('/universe/moments'),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Paper(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(
                Icons.gesture,
                color: Palette.forest,
                size: 30,
              ),
              title: Text(
                'Nos petits signes',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              subtitle: const Text(
                'Ta main, la mienne. Un langage à nous.',
                style: TextStyle(fontSize: 12),
              ),
              trailing: const Icon(Icons.arrow_forward, size: 18),
              onTap: () => context.push('/universe/signs'),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Paper(
            color: Palette.forest,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(
                Icons.local_movies_outlined,
                color: Palette.gold,
                size: 30,
              ),
              title: Text(
                'Notre cinéma',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(color: Palette.ivory),
              ),
              subtitle: const Text(
                'Deux places. Mille histoires.',
                style: TextStyle(color: Palette.ivory, fontSize: 12),
              ),
              trailing: const Icon(
                Icons.arrow_forward,
                color: Palette.gold,
                size: 18,
              ),
              onTap: () => context.push('/universe/cinema'),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Paper(
            color: Palette.cream,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(
                Icons.style_outlined,
                color: Palette.forest,
                size: 30,
              ),
              title: Text(
                'Notre quiz du jour',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              subtitle: const Text(
                'Réponds, devine, marquez des points.',
                style: TextStyle(fontSize: 12),
              ),
              trailing: const Icon(Icons.arrow_forward, size: 18),
              onTap: () => context.push('/universe/quiz'),
            ),
          ),
        ),
        for (final s in [
          TogetherSpace.happiness,
          TogetherSpace.dua,
          TogetherSpace.intention,
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Paper(
              color: s.kind == EntryKind.happiness ? Palette.cream : null,
              child: InkWell(
                onTap: () => context.go(s.path),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Icon(spaceIcon(s), color: Palette.forest, size: 30),
                      const SizedBox(width: 18),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.title,
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 5),
                            Text(
                              entries.where((e) => e.kind == s.kind).isEmpty
                                  ? s.subtitle
                                  : '${entries.where((e) => e.kind == s.kind).length} moment(s) dans cet espace',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Icon(Icons.arrow_forward, size: 18),
                    ],
                  ),
                ),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Paper(
            color: Palette.cream,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(
                Icons.sports_esports_outlined,
                color: Palette.forest,
                size: 30,
              ),
              title: Text(
                'Nos jeux à deux',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              subtitle: const Text(
                'Memory, puzzle et mots mêlés : choisissons notre jeu.',
                style: TextStyle(fontSize: 12),
              ),
              trailing: const Icon(Icons.arrow_forward, size: 18),
              onTap: () => context.push('/universe/games'),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Paper(
            color: Palette.cream,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.card_giftcard, color: Palette.forest),
              title: Text(
                'Les petites attentions',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              subtitle: const Text('Des bons à offrir, des douceurs à vivre.'),
              trailing: const Icon(Icons.arrow_forward, size: 18),
              onTap: () => context.push('/universe/attentions'),
            ),
          ),
        ),
        const SizedBox(height: 26),
      ],
    );
  }
}
