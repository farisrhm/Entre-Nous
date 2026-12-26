import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../../app/theme.dart';
import '../../../core/application/providers.dart';
import '../../../core/data/private_photos.dart';
import '../../../core/data/supabase_wedding_repository.dart';
import '../../../core/widgets/shared.dart';
import '../data/surprise_store.dart';
import '../domain/calendar_surprise.dart';
import '../domain/first_surprise.dart';
import 'first_surprise_sheet.dart';
import 'surprises_page.dart';

class PrepareSurprisesPage extends ConsumerWidget {
  const PrepareSurprisesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allowed = canPrepareSurprises(ref);
    return Scaffold(
      appBar: AppBar(title: const Text('Préparer les enveloppes')),
      body: !allowed
          ? const Center(child: Text('Cet espace garde ses secrets.'))
          : ref
                .watch(preparedSurprisesProvider)
                .when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (_, _) => Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            'Les enveloppes n’ont pas pu être chargées.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                        TextButton(
                          onPressed: () =>
                              ref.invalidate(preparedSurprisesProvider),
                          child: const Text('Réessayer'),
                        ),
                      ],
                    ),
                  ),
                  data: (prepared) => ListView.builder(
                    itemCount: 30,
                    itemBuilder: (context, i) {
                      final day = i + 1;
                      final surprise = prepared[day];
                      return ListTile(
                        leading: Text(
                          '$day'.padLeft(2, '0'),
                          style: const TextStyle(
                            fontFamily: 'Cormorant Garamond',
                            fontSize: 26,
                          ),
                        ),
                        title: Text(
                          surprise?.title ??
                              (builtInEnvelopes.contains(i)
                                  ? 'Surprise intégrée à l’appli'
                                  : 'À préparer'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(CalendarSurprise.dateLabel(day)),
                        trailing: Icon(
                          surprise == null
                              ? Icons.edit_outlined
                              : Icons.check_circle_outline,
                          color: Palette.gold,
                        ),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                SurpriseEditorPage(day: day, initial: surprise),
                          ),
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}

class SurpriseEditorPage extends ConsumerStatefulWidget {
  final int day;
  final CalendarSurprise? initial;
  const SurpriseEditorPage({super.key, required this.day, this.initial});

  @override
  ConsumerState<SurpriseEditorPage> createState() => _SurpriseEditorPageState();
}

class _SurpriseEditorPageState extends ConsumerState<SurpriseEditorPage> {
  late final title = TextEditingController(text: widget.initial?.title);
  late final message = TextEditingController(text: widget.initial?.message);
  late final link = TextEditingController(text: widget.initial?.link);
  late final linkLabel = TextEditingController(text: widget.initial?.linkLabel);
  late String? photo = widget.initial?.photo;
  bool busy = false;

  bool get dirty =>
      title.text != (widget.initial?.title ?? '') ||
      message.text != (widget.initial?.message ?? '') ||
      link.text != (widget.initial?.link ?? '') ||
      linkLabel.text != (widget.initial?.linkLabel ?? '') ||
      photo != widget.initial?.photo;

  @override
  void dispose() {
    for (final field in [title, message, link, linkLabel]) {
      field.dispose();
    }
    super.dispose();
  }

  /// Throws a readable message when the envelope is incomplete.
  CalendarSurprise read() {
    if (title.text.trim().isEmpty) throw Exception('Ajoute un titre.');
    Uri? url;
    var address = link.text.trim();
    if (address.isNotEmpty) {
      if (!address.contains('://')) address = 'https://$address';
      url = FirstSurprise.parseUrl(address);
      if (url == null) {
        throw Exception('Le lien doit être une adresse https:// complète.');
      }
    }
    if (message.text.trim().isEmpty && url == null && photo == null) {
      throw Exception('Ajoute un message, une photo ou un lien.');
    }
    final label = linkLabel.text.trim();
    return CalendarSurprise(
      day: widget.day,
      title: title.text.trim(),
      message: message.text.trim(),
      link: url?.toString(),
      linkLabel: url == null || label.isEmpty ? null : label,
      photo: photo,
    );
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> pickPhoto() => run(() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file == null) return;
    if (await file.length() > PrivatePhotos.maxBytes) {
      throw Exception('La photo doit peser au maximum 20 Mio.');
    }
    final bytes = await file.readAsBytes();
    final mime = switch (bytes) {
      [0xff, 0xd8, ...] => 'jpeg',
      [0x89, 0x50, ...] => 'png',
      [0x52, 0x49, 0x46, 0x46, _, _, _, _, 0x57, 0x45, 0x42, 0x50, ...] =>
        'webp',
      _ => throw Exception('Choisis une photo JPEG, PNG ou WebP.'),
    };
    final repository =
        ref.read(repositoryProvider) as SupabaseWeddingRepository;
    final uploaded = await repository.uploadPhoto(bytes, mime);
    if (mounted) setState(() => photo = uploaded);
  });

  void preview() {
    try {
      showCustomSurprise(context, read());
    } catch (e) {
      showError(context, e);
    }
  }

  void close(String confirmation) {
    if (!mounted) return;
    ref.invalidate(preparedSurprisesProvider);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(confirmation)));
    Navigator.of(context).pop();
  }

  Future<void> save() => run(() async {
    final surprise = read();
    try {
      await ref.read(surpriseStoreProvider).save(surprise);
    } catch (_) {
      throw Exception('L’enveloppe n’a pas pu être enregistrée. Réessaie.');
    }
    close('Enveloppe ${widget.day} enregistrée.');
  });

  Future<bool> confirm(String question, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(question),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Annuler'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> reset() async {
    if (!await confirm(
      'Effacer ce contenu et rétablir celui de l’appli ?',
      'Rétablir',
    )) {
      return;
    }
    await run(() async {
      try {
        await ref.read(surpriseStoreProvider).reset(widget.day);
      } catch (_) {
        throw Exception('Le contenu n’a pas pu être rétabli. Réessaie.');
      }
      close('Contenu d’origine rétabli.');
    });
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) async {
      if (didPop || busy) return;
      if (!dirty || await confirm('Quitter sans enregistrer ?', 'Quitter')) {
        if (context.mounted) Navigator.of(context).pop();
      }
    },
    child: Scaffold(
      appBar: AppBar(
        title: Text(
          'Enveloppe ${widget.day} · ${CalendarSurprise.dateLabel(widget.day)}',
        ),
      ),
      body: PageBody(
        children: [
          const SizedBox(height: 24),
          if (widget.initial == null &&
              builtInEnvelopes.contains(widget.day - 1)) ...[
            const Text(
              'Cette enveloppe a déjà une surprise intégrée à l’appli. '
              'Ce que tu enregistres ici la remplacera.',
            ),
            const SizedBox(height: 20),
          ],
          TextField(
            controller: title,
            maxLength: 120,
            decoration: const InputDecoration(labelText: 'Titre'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: message,
            maxLength: 4000,
            minLines: 4,
            maxLines: 12,
            decoration: const InputDecoration(labelText: 'Message'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: link,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'Lien (facultatif)'),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: linkLabel,
            maxLength: 40,
            decoration: const InputDecoration(
              labelText: 'Texte du bouton',
              hintText: 'Découvrir',
            ),
          ),
          const SizedBox(height: 12),
          if (photo != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Photo(photo!, height: 200),
            ),
            TextButton(
              onPressed: busy ? null : () => setState(() => photo = null),
              child: const Text('Retirer la photo'),
            ),
          ] else
            OutlinedButton.icon(
              onPressed: busy ? null : pickPhoto,
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: const Text('Ajouter une photo'),
            ),
          const SizedBox(height: 28),
          OutlinedButton(
            onPressed: busy ? null : preview,
            child: const Text('Voir l’aperçu'),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: busy ? null : save,
            child: Text(busy ? 'Un instant…' : 'Enregistrer l’enveloppe'),
          ),
          if (widget.initial != null)
            TextButton(
              onPressed: busy ? null : reset,
              child: const Text('Rétablir le contenu d’origine'),
            ),
        ],
      ),
    ),
  );
}
