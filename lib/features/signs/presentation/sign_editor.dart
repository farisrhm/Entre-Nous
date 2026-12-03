import 'dart:async';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/theme.dart';
import '../../../core/application/providers.dart';
import '../data/sign_store.dart';
import '../domain/little_sign.dart';
import 'sign_paper.dart';

class SignEditor extends ConsumerStatefulWidget {
  final LittleSign? original;
  const SignEditor({super.key, this.original});
  @override
  ConsumerState<SignEditor> createState() => _SignEditorState();
}

class _SignEditorState extends ConsumerState<SignEditor>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late SignRecorder recorder;
  late String id;
  late final SignStore store;
  late final AnimationController player;
  int? pointer;
  bool sending = false, preview = false, uncertain = false;
  String? error;
  Timer? draftTimer;
  Future<void> draftTail = Future.value();
  String? get replyTo => widget.original?.id;
  bool get blocked => sending || preview || uncertain;
  @override
  void initState() {
    super.initState();
    player = AnimationController(vsync: this)
      ..addListener(() => setState(() {}));
    WidgetsBinding.instance.addObserver(this);
    store = ref.read(signStoreProvider);
    final draft = store.draft(replyTo);
    id = replyTo ?? draft?['id'] as String? ?? newSignId();
    try {
      recorder = SignRecorder(
        draft == null
            ? SignGesture.empty
            : SignGesture.fromJson(Map<String, dynamic>.from(draft['gesture'])),
      );
      uncertain = draft?['pending'] == true;
    } catch (_) {
      recorder = SignRecorder();
    }
  }

  Future<void> persist() {
    final gesture = recorder.gesture;
    final pending = uncertain;
    final next = draftTail.then(
      (_) => store.saveDraft(replyTo, id, gesture, pending: pending),
    );
    draftTail = next.catchError((Object _) {
      if (mounted) {
        setState(
          () => error =
              'Le brouillon n’a pas pu être sauvegardé sur ce téléphone.',
        );
      }
    });
    return draftTail;
  }

  void scheduleDraft() {
    draftTimer ??= Timer(const Duration(milliseconds: 500), () {
      draftTimer = null;
      unawaited(persist());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      recorder.end();
      pointer = null;
      unawaited(persist());
      player.stop();
    }
  }

  void down(PointerDownEvent e, Size size) {
    if (blocked || pointer != null) return;
    if (recorder.begin(
      Offset(e.localPosition.dx / size.width, e.localPosition.dy / size.height),
      e.timeStamp.inMilliseconds,
    )) {
      pointer = e.pointer;
      setState(() {});
      scheduleDraft();
    } else {
      setState(
        () => error =
            'La feuille est pleine : tu peux prévisualiser et envoyer ton signe.',
      );
    }
  }

  void move(PointerMoveEvent e, Size size) {
    if (e.pointer != pointer || blocked) return;
    recorder.add(
      Offset(e.localPosition.dx / size.width, e.localPosition.dy / size.height),
      e.timeStamp.inMilliseconds,
    );
    setState(() {});
    scheduleDraft();
  }

  void up(PointerUpEvent e, Size size) {
    if (e.pointer != pointer) return;
    recorder.add(
      Offset(e.localPosition.dx / size.width, e.localPosition.dy / size.height),
      e.timeStamp.inMilliseconds,
    );
    recorder.end();
    pointer = null;
    setState(() {});
    unawaited(persist());
  }

  Future<void> send() async {
    if (sending || recorder.gesture.isEmpty) return;
    recorder.end();
    pointer = null;
    setState(() {
      sending = true;
      uncertain = true;
      error = null;
      preview = false;
    });
    player.stop();
    await persist();
    try {
      await store.send(id, recorder.gesture, reply: replyTo != null);
      draftTimer?.cancel();
      draftTimer = null;
      await draftTail;
      await store.clearDraft(replyTo);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              store.local
                  ? 'Signe conservé dans cet atelier.'
                  : replyTo == null
                  ? 'Ton petit signe est arrivé dans votre espace.'
                  : 'Vos deux gestes sont maintenant réunis.',
            ),
          ),
        );
        Navigator.pop(context);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'L’envoi n’a pas pu être confirmé. Ton geste est conservé. Réessaie : il ne sera pas envoyé deux fois.',
        );
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    draftTimer?.cancel();
    player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final g = recorder.gesture;
    final first = widget.original?.gesture ?? g;
    final second = widget.original == null ? null : g;
    final duration =
        first.duration + (second == null ? 0 : 650 + second.duration);
    final reduced =
        MediaQuery.disableAnimationsOf(context) ||
        ref.watch(settingsProvider).reduceMotion;
    return PopScope(
      canPop: !sending,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            replyTo == null
                ? 'Un petit signe pour toi'
                : 'Ma main rejoint la tienne',
          ),
        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 12, 22, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'À FLEUR DE DOIGTS',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 10,
                      letterSpacing: 2.4,
                      color: Palette.forest,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    replyTo == null
                        ? 'Ce que les mots\nne disent pas.'
                        : 'Je te réponds,\ndu bout des doigts.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    preview
                        ? 'Ton rythme, tes pauses, ton geste.'
                        : replyTo == null
                        ? 'Dessine doucement. Chaque pause fait partie du signe.'
                        : 'Son geste reste intact. Ajoute le tien en terre rosée.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12, height: 1.6),
                  ),
                  const SizedBox(height: 22),
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: Semantics(
                        label:
                            'Feuille de dessin. Trace un signe avec un doigt.',
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final size = Size.square(constraints.maxWidth);
                            return RepaintBoundary(
                              child: SignPaper(
                                first: first,
                                second: second,
                                playhead: preview && !reduced
                                    ? (player.value * duration).round()
                                    : null,
                                child: RawGestureDetector(
                                  gestures: {
                                    EagerGestureRecognizer:
                                        GestureRecognizerFactoryWithHandlers<
                                          EagerGestureRecognizer
                                        >(
                                          () => EagerGestureRecognizer(),
                                          (_) {},
                                        ),
                                  },
                                  child: Listener(
                                    behavior: HitTestBehavior.opaque,
                                    onPointerDown: (e) => down(e, size),
                                    onPointerMove: (e) => move(e, size),
                                    onPointerUp: (e) => up(e, size),
                                    onPointerCancel: (e) {
                                      if (e.pointer == pointer) {
                                        recorder.cancel();
                                        pointer = null;
                                        setState(() {});
                                        unawaited(persist());
                                      }
                                    },
                                    child: g.isEmpty && replyTo == null
                                        ? IgnorePointer(
                                            child: Center(
                                              child: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    Icons.gesture,
                                                    color: Palette.gold
                                                        .withValues(alpha: .65),
                                                    size: 38,
                                                  ),
                                                  const SizedBox(height: 12),
                                                  const Text(
                                                    'Ta main commence l’histoire',
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      color: Palette.forest,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          )
                                        : const SizedBox.expand(),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    children: [
                      IconButton(
                        tooltip: 'Annuler le dernier trait',
                        onPressed: blocked || g.isEmpty
                            ? null
                            : () {
                                setState(() => recorder.undo());
                                unawaited(persist());
                              },
                        icon: const Icon(Icons.undo, size: 22),
                      ),
                      IconButton(
                        tooltip: 'Effacer mon tracé',
                        onPressed: blocked || g.isEmpty
                            ? null
                            : () async {
                                final clear = await showDialog<bool>(
                                  context: context,
                                  builder: (c) => AlertDialog(
                                    title: const Text('Une nouvelle page ?'),
                                    content: const Text(
                                      'Seul ton tracé sera effacé.',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(c, false),
                                        child: const Text('Garder'),
                                      ),
                                      TextButton(
                                        onPressed: () => Navigator.pop(c, true),
                                        child: const Text('Recommencer'),
                                      ),
                                    ],
                                  ),
                                );
                                if (clear == true && mounted) {
                                  setState(() => recorder = SignRecorder());
                                  unawaited(persist());
                                }
                              },
                        icon: const Icon(Icons.restart_alt, size: 22),
                      ),
                      TextButton.icon(
                        onPressed: sending || g.isEmpty
                            ? null
                            : () {
                                setState(() => preview = !preview);
                                if (preview) {
                                  player.duration = Duration(
                                    milliseconds: duration.clamp(1, 240650),
                                  );
                                  reduced
                                      ? player.value = 1
                                      : player.forward(from: 0);
                                } else {
                                  player.stop();
                                }
                              },
                        icon: Icon(
                          preview ? Icons.edit_outlined : Icons.play_arrow,
                          size: 20,
                        ),
                        label: Text(
                          preview ? 'Revenir au dessin' : 'Prévisualiser',
                        ),
                      ),
                    ],
                  ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        error!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: sending || g.isEmpty || pointer != null
                        ? null
                        : send,
                    icon: sending
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.north_east, size: 18),
                    label: Text(
                      sending
                          ? 'Ton geste voyage…'
                          : uncertain
                          ? 'Réessayer l’envoi'
                          : replyTo == null
                          ? 'Lui confier mon signe'
                          : 'Réunir nos deux gestes',
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Brouillon gardé sur ce téléphone.\nUne fois envoyé, ton geste reste tel que tu l’as confié.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11, height: 1.6),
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
