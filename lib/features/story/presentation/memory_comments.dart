import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../app/theme.dart';
import '../../../core/application/providers.dart';
import '../data/memory_comment_store.dart';
import '../domain/memory_comment.dart';

class MemoryComments extends ConsumerStatefulWidget {
  final String memoryId;
  const MemoryComments({super.key, required this.memoryId});
  @override
  ConsumerState<MemoryComments> createState() => _MemoryCommentsState();
}

class _MemoryCommentsState extends ConsumerState<MemoryComments>
    with WidgetsBindingObserver {
  final text = TextEditingController();
  final focus = FocusNode();
  final composer = GlobalKey();
  List<MemoryComment> comments = [];
  MemoryComment? editing;
  ({String id, String body, int version})? pending;
  Timer? timer;
  bool loading = true, busy = false;
  String? error;
  int page = 0, ticket = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(load());
    timer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (!busy &&
          ModalRoute.of(context)?.isCurrent == true &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        unawaited(load(quiet: true));
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !busy) {
      unawaited(load(quiet: true));
    }
  }

  Future<void> load({bool quiet = false}) async {
    final request = ++ticket;
    if (!quiet) setState(() => loading = true);
    try {
      final rows = await ref
          .read(memoryCommentStoreProvider)
          .list(widget.memoryId, page);
      if (mounted && request == ticket) {
        setState(() {
          comments = rows;
          loading = false;
          if (pending == null) error = null;
        });
      }
    } catch (_) {
      if (mounted && request == ticket) {
        setState(() {
          loading = false;
          error =
              'Les commentaires ne peuvent pas être actualisés pour le moment.';
        });
      }
    }
  }

  Future<void> send() async {
    if (busy || text.text.trim().isEmpty) return;
    if (text.text.trim().runes.length > 2000) {
      setState(
        () => error = 'Ce commentaire est trop long. Raccourcis-le un peu.',
      );
      return;
    }
    pending ??= (
      id: editing?.id ?? newCommentId(),
      body: text.text.trim(),
      version: editing?.version ?? 0,
    );
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final submission = pending!;
      await ref
          .read(memoryCommentStoreProvider)
          .save(
            submission.id,
            widget.memoryId,
            submission.body,
            version: submission.version,
          );
      if (!mounted) return;
      text.clear();
      focus.unfocus();
      setState(() {
        pending = null;
        editing = null;
        page = 0;
      });
      await load();
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'L’enregistrement n’a pas pu être confirmé. Ton texte est conservé : réessaie sans l’envoyer deux fois.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void edit(MemoryComment comment) {
    if (busy) return;
    setState(() {
      editing = comment;
      pending = null;
      error = null;
      text.text = comment.body;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      focus.requestFocus();
      final c = composer.currentContext;
      if (c != null) {
        Scrollable.ensureVisible(
          c,
          duration:
              MediaQuery.disableAnimationsOf(context) ||
                  ref.read(settingsProvider).reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 200),
        );
      }
    });
  }

  Future<void> remove(MemoryComment comment) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Supprimer ton commentaire ?'),
        content: const Text(
          'Le souvenir et les messages de l’autre restent conservés.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Garder'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => busy = true);
    try {
      await ref.read(memoryCommentStoreProvider).delete(comment);
      if (!mounted) return;
      if (editing?.id == comment.id) {
        text.clear();
        editing = null;
        pending = null;
      }
      await load();
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'La suppression a échoué. Actualise les commentaires puis réessaie.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    text.dispose();
    focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(memoryCommentStoreProvider),
        repo = ref.watch(repositoryProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 24),
        Divider(color: Palette.gold.withValues(alpha: .35)),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: Text(
                'Nos mots autour\nde ce souvenir',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
            ),
            IconButton(
              tooltip: 'Actualiser les commentaires',
              onPressed: busy ? null : load,
              icon: const Icon(Icons.refresh, size: 20),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (loading) const LinearProgressIndicator(minHeight: 2),
        if (comments.isEmpty && !loading && error == null)
          const Padding(
            padding: EdgeInsets.only(bottom: 18),
            child: Text(
              'Un détail oublié, un sourire retrouvé…\nLaisse quelques mots sous ce souvenir.',
              style: TextStyle(height: 1.6, fontSize: 13),
            ),
          ),
        if (page > 0 || comments.length == 20)
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton(
                onPressed: busy || loading || comments.length < 20
                    ? null
                    : () {
                        setState(() => page++);
                        unawaited(load());
                      },
                child: const Text('Plus anciens'),
              ),
              Text('Page ${page + 1}', style: const TextStyle(fontSize: 11)),
              TextButton(
                onPressed: busy || loading || page == 0
                    ? null
                    : () {
                        setState(() => page--);
                        unawaited(load());
                      },
                child: const Text('Plus récents'),
              ),
            ],
          ),
        for (final comment in comments)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: comment.authorId == store.userId
                    ? Palette.cream
                    : const Color(0xFFFFFCF6),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Palette.gold.withValues(alpha: .2)),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 10, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                repo.members
                                        .where((m) => m.id == comment.authorId)
                                        .firstOrNull
                                        ?.name ??
                                    (comment.authorId == store.userId
                                        ? 'Toi'
                                        : 'Nous'),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '${DateFormat('d MMM · HH:mm', 'fr').format(comment.createdAt.toLocal())}${comment.version > 1 ? ' · modifié' : ''}',
                                style: const TextStyle(
                                  fontSize: 10,
                                  height: 1.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (comment.authorId == store.userId)
                          PopupMenuButton<String>(
                            key: ValueKey('comment-menu-${comment.id}'),
                            tooltip: 'Options de mon commentaire',
                            enabled: !busy && pending == null,
                            padding: EdgeInsets.zero,
                            icon: const Icon(Icons.more_horiz, size: 19),
                            onSelected: (value) => value == 'edit'
                                ? edit(comment)
                                : unawaited(remove(comment)),
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'edit',
                                child: Text('Modifier mon commentaire'),
                              ),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text('Supprimer mon commentaire'),
                              ),
                            ],
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SelectableText(
                      comment.body,
                      style: const TextStyle(height: 1.55, fontSize: 14),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(
              error!,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 12,
              ),
            ),
          ),
        if (editing != null)
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('Modifier tes mots', style: TextStyle(fontSize: 12)),
              TextButton(
                onPressed: busy
                    ? null
                    : () {
                        setState(() {
                          editing = null;
                          pending = null;
                          error = null;
                          text.clear();
                        });
                        unawaited(load());
                      },
                child: const Text('Annuler'),
              ),
            ],
          ),
        TextField(
          key: composer,
          controller: text,
          focusNode: focus,
          readOnly: busy || pending != null,
          minLines: 1,
          maxLines: 5,
          maxLength: 1000,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            hintText: 'Un petit mot sur ce souvenir…',
            labelText: 'Ton commentaire',
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(
            onPressed: busy || text.text.trim().isEmpty ? null : send,
            icon: busy
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.north_east, size: 17),
            label: Text(
              busy
                  ? 'Enregistrement…'
                  : pending != null
                  ? 'Réessayer'
                  : editing != null
                  ? 'Enregistrer'
                  : 'Envoyer',
            ),
          ),
        ),
      ],
    );
  }
}
