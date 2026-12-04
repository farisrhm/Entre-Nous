import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/theme.dart';
import '../../../core/application/providers.dart';
import '../../../core/domain/entry.dart';
import '../../../core/widgets/shared.dart';
import '../domain/thought_kind.dart';

class ThoughtAction extends ConsumerStatefulWidget {
  const ThoughtAction({super.key});
  @override
  ConsumerState<ThoughtAction> createState() => _ThoughtActionState();
}

class _ThoughtActionState extends ConsumerState<ThoughtAction> {
  late ThoughtKind selected;
  bool sending = false;
  Entry? pending;
  String get preferenceKey =>
      'thought.last-kind.${ref.read(repositoryProvider).userId ?? 'local'}';
  @override
  void initState() {
    super.initState();
    selected = ThoughtKind.fromCode(
      ref.read(preferencesProvider).getString(preferenceKey),
    );
  }

  Future<void> choose() async {
    if (sending) return;
    final choice = await showModalBottomSheet<ThoughtKind>(
      context: context,
      backgroundColor: Palette.ivory,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .8,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
            children: [
              Text(
                'Une attention pour toi',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              const Text(
                'Choisis tes mots, puis envoie-les.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 16),
              for (final kind in ThoughtKind.values)
                ListTile(
                  key: ValueKey('thought-choice-${kind.code}'),
                  title: Text(kind.label),
                  subtitle: Text(
                    kind.description,
                    style: const TextStyle(fontSize: 12),
                  ),
                  selected: kind == selected,
                  selectedColor: Palette.forest,
                  trailing: kind == selected
                      ? const Icon(Icons.check, size: 18, color: Palette.forest)
                      : null,
                  onTap: () => Navigator.pop(context, kind),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (choice == null || !mounted) return;
    setState(() {
      if (selected != choice) pending = null;
      selected = choice;
    });
    try {
      final saved = await ref
          .read(preferencesProvider)
          .setString(preferenceKey, choice.code);
      if (!saved) throw StateError('Preference not saved');
    } catch (_) {
      if (mounted) {
        showError(
          context,
          'Ce choix n’a pas pu être mémorisé sur ce téléphone.',
        );
      }
    }
  }

  Future<void> send() async {
    if (sending) return;
    final kind = selected;
    pending ??= Entry(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      kind: EntryKind.thought,
      fields: {
        'title': kind.label,
        'variant': kind.code,
        'sentAt': DateTime.now().toUtc().toIso8601String(),
      },
    );
    setState(() => sending = true);
    try {
      await ref.read(entriesProvider.notifier).save(pending!);
      pending = null;
      if (mounted) {
        await showReading(
          context,
          kind.label,
          'Ton attention est déposée avec amour dans votre espace.',
        );
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 320),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: FilledButton.tonal(
            key: const ValueKey('send-thought'),
            onPressed: sending ? null : send,
            onLongPress: sending ? null : choose,
            child: Text(
              sending ? 'Envoi…' : '${selected.label}  ♡',
              textAlign: TextAlign.center,
            ),
          ),
        ),
        const SizedBox(width: 4),
        IconButton(
          tooltip: 'Choisir une attention',
          onPressed: sending ? null : choose,
          color: Palette.ivory,
          disabledColor: Palette.sage,
          icon: const Icon(Icons.keyboard_arrow_down, size: 22),
        ),
      ],
    ),
  );
}
