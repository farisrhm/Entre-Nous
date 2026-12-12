import 'memory_comments.dart';
import '../film/memory_film_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/application/providers.dart';
import '../../../core/domain/entry.dart';
import '../../../core/widgets/shared.dart';
import '../../../core/widgets/entry_editor.dart';
import '../domain/memory_album.dart';
import 'memory_gallery.dart';
import 'memory_reactions.dart';

class MemoryDetailPage extends ConsumerWidget {
  final String memoryId;
  const MemoryDetailPage({super.key, required this.memoryId});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entry = (ref.watch(entriesProvider).value ?? <Entry>[])
        .where((e) => e.kind == EntryKind.memory && e.id == memoryId)
        .firstOrNull;
    return Scaffold(
      appBar: AppBar(title: const Text('Un instant de nous')),
      body: SafeArea(
        child: entry == null
            ? const Center(child: Text('Ce souvenir n’est plus disponible.'))
            : ListView(
                padding: const EdgeInsets.all(22),
                children: [
                  ReactableMemory(
                    memoryId: memoryId,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: AlbumCover(
                            photos: MemoryAlbum.photosOf(entry),
                            title: entry.text('title'),
                            memoryId: memoryId,
                          ),
                        ),
                        const SizedBox(height: 24),
                        Eyebrow(
                          entry.text('date').isEmpty
                              ? 'UN INSTANT PRÉCIEUX'
                              : entry.text('date'),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          entry.text('title'),
                          style: Theme.of(context).textTheme.headlineLarge,
                        ),
                        const SizedBox(height: 18),
                        SelectableText(
                          entry.text('body'),
                          style: const TextStyle(height: 1.7),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 16,
                    children: [
                      TextButton.icon(
                        onPressed: () => editEntry(context, entry),
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: const Text('Modifier'),
                      ),
                      IconButton(
                        tooltip: 'Supprimer le souvenir',
                        icon: const Icon(Icons.delete_outline, size: 20),
                        onPressed: () async {
                          if (!await confirmDelete(context)) return;
                          try {
                            await ref
                                .read(entriesProvider.notifier)
                                .delete(entry);
                            if (context.mounted) Navigator.pop(context);
                          } catch (error) {
                            if (context.mounted) showError(context, error);
                          }
                        },
                      ),
                    ],
                  ),
                  if (MemoryAlbum.photosOf(entry).isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: OutlinedButton.icon(
                        icon: const Icon(
                          Icons.movie_creation_outlined,
                          size: 20,
                        ),
                        label: const Text('Le film de nous'),
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => MemoryFilmPage(
                              title: entry.text('title'),
                              photos: MemoryAlbum.photosOf(entry),
                            ),
                          ),
                        ),
                      ),
                    ),
                  MemoryComments(key: ValueKey(memoryId), memoryId: memoryId),
                ],
              ),
      ),
    );
  }
}
