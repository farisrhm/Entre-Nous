import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';
import '../../../app/theme.dart';
import '../../../core/application/providers.dart';
import '../../../core/data/private_photos.dart';
import '../../../core/widgets/shared.dart';
import 'film_exporter.dart';
import 'film_scene.dart';
import 'film_player.dart';

class MemoryFilmPage extends ConsumerStatefulWidget {
  final String title;
  final List<String> photos;

  /// Photos go two by two: one scene per shared moment.
  final bool pairs;
  const MemoryFilmPage({
    super.key,
    required this.title,
    required this.photos,
    this.pairs = false,
  });
  int get scenes => pairs ? photos.length ~/ 2 : photos.length;
  @override
  ConsumerState<MemoryFilmPage> createState() => _MemoryFilmPageState();
}

class _MemoryFilmPageState extends ConsumerState<MemoryFilmPage>
    with WidgetsBindingObserver {
  FilmExporter? exporter;
  VideoPlayerController? player;
  bool busy = false, music = true, saving = false, saved = false;
  double progress = 0;
  String status = '', error = '';
  String? path;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      player?.pause();
      // Rendering cannot continue reliably with the Flutter engine suspended.
      if (busy) {
        exporter?.cancel();
        if (mounted) {
          setState(
            () => status = 'Création interrompue. Tu pourras réessayer.',
          );
        }
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    exporter?.cancel();
    final old = exporter;
    final pending = busy;
    final video = player;
    unawaited(() async {
      await video?.dispose();
      if (!pending) await old?.cleanup();
    }());
    super.dispose();
  }

  Future<void> generate() async {
    if (busy || saving) return;
    final reduce =
        MediaQuery.disableAnimationsOf(context) ||
        ref.read(settingsProvider).reduceMotion;
    final repo = ref.read(repositoryProvider);
    setState(() {
      busy = true;
      error = '';
      progress = 0;
      status = 'Ouverture du coffret…';
    });
    await player?.dispose();
    player = null;
    await exporter?.cleanup();
    final job = FilmExporter();
    exporter = job;
    VideoPlayerController? next;
    try {
      final result = await job.create(
        sources: widget.photos,
        pairs: widget.pairs,
        title: widget.title,
        music: music,
        reduceMotion: reduce,
        repository: repo is PrivatePhotoRepository
            ? repo as PrivatePhotoRepository
            : null,
        progress: (value, label) {
          if (mounted) {
            setState(() {
              progress = value;
              status = label;
            });
          }
        },
      );
      if (!mounted) {
        await job.cleanup();
        return;
      }
      next = VideoPlayerController.file(File(result));
      await next.initialize();
      if (!mounted) {
        await next.dispose();
        await job.cleanup();
        return;
      }
      player = next;
      setState(() {
        path = result;
        saved = false;
      });
    } on FilmCancelled {
      if (mounted) {
        setState(
          () => error = 'Création interrompue. Tes photos sont intactes.',
        );
      }
    } catch (_) {
      await next?.dispose();
      if (mounted) {
        setState(
          () => error =
              'Le film n’a pas pu être créé. Vérifie ta connexion pour les photos et l’espace disponible, puis réessaie.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save() async {
    if (path == null || saving || saved) return;
    setState(() => saving = true);
    try {
      final didSave = await FilmExporter.channel.invokeMethod<bool>('save', {
        'path': path,
      });
      if (mounted && didSave == true) {
        setState(() => saved = true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Votre film est enregistré.')),
        );
      }
    } catch (_) {
      if (mounted) {
        showError(
          context,
          'Autorise l’ajout aux photos dans les réglages du téléphone, ou utilise Partager pour conserver le film.',
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> share() async {
    if (path == null || saving) return;
    final box = context.findRenderObject() as RenderBox?;
    setState(() => saving = true);
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(path!, mimeType: 'video/mp4')],
          title: widget.title,
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (_) {
      if (mounted) {
        showError(
          context,
          'Le partage n’a pas pu s’ouvrir. Tu peux enregistrer la vidéo.',
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final video = player;
    return PopScope(
      canPop: !busy && !saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && busy) {
          exporter?.cancel();
          setState(() => status = 'Annulation…');
        }
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Le film de nous')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
            children: [
              const Eyebrow('NOS INSTANTS, EN MOUVEMENT'),
              const SizedBox(height: 12),
              Text(
                widget.title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 20),
              Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: 360,
                    maxHeight: MediaQuery.sizeOf(context).height * .53,
                  ),
                  child: AspectRatio(
                    aspectRatio: 9 / 16,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: ColoredBox(
                        color: Palette.cream,
                        child: video != null && video.value.isInitialized
                            ? FilmPlayer(video: video)
                            : Stack(
                                fit: StackFit.expand,
                                children: [
                                  if (widget.photos.isNotEmpty)
                                    Photo(widget.photos.first),
                                  const DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          Colors.transparent,
                                          Color(0xE6243B32),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const Positioned(
                                    left: 20,
                                    right: 20,
                                    bottom: 30,
                                    child: Column(
                                      children: [
                                        Text(
                                          'A & F',
                                          style: TextStyle(
                                            fontFamily: 'Cormorant Garamond',
                                            fontSize: 48,
                                            color: Palette.ivory,
                                          ),
                                        ),
                                        Text(
                                          'Un souvenir à revivre.',
                                          style: TextStyle(
                                            color: Palette.ivory,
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
              const SizedBox(height: 22),
              if (busy) ...[
                LinearProgressIndicator(
                  value: progress,
                  color: Palette.gold,
                  backgroundColor: Palette.cream,
                  borderRadius: BorderRadius.circular(4),
                ),
                const SizedBox(height: 12),
                Text(
                  '$status  ${(progress * 100).round()} %',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Garde cet écran ouvert pendant la création.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12),
                ),
                TextButton(
                  onPressed: () {
                    exporter?.cancel();
                    setState(() => status = 'Annulation…');
                  },
                  child: const Text('Annuler'),
                ),
              ] else if (video != null && video.value.isInitialized) ...[
                const Text(
                  'Votre histoire, à garder tout près.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: saving || saved ? null : save,
                  icon: Icon(saved ? Icons.check : Icons.save_alt),
                  label: Text(
                    saving
                        ? 'Un instant…'
                        : saved
                        ? 'Film enregistré'
                        : 'Enregistrer la vidéo',
                  ),
                ),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 12,
                  children: [
                    TextButton.icon(
                      onPressed: saving ? null : share,
                      icon: const Icon(Icons.ios_share, size: 18),
                      label: const Text('Partager'),
                    ),
                    TextButton(
                      onPressed: saving
                          ? null
                          : () async {
                              await player?.dispose();
                              if (mounted) {
                                setState(() {
                                  player = null;
                                  path = null;
                                });
                              }
                            },
                      child: const Text('Recréer'),
                    ),
                  ],
                ),
              ] else ...[
                Text(
                  '${widget.photos.length} photos · ${widget.scenes >= 2 ? FilmTimeline(widget.scenes).duration.round() : 0} secondes\nDes fondus délicats, une histoire à vous.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(height: 1.7, fontSize: 13),
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Une mélodie douce',
                    style: TextStyle(fontSize: 14),
                  ),
                  subtitle: const Text(
                    'Composition originale · sans paroles',
                    style: TextStyle(fontSize: 11),
                  ),
                  value: music,
                  onChanged: (value) => setState(() => music = value),
                ),
                if (error.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      error,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                FilledButton.icon(
                  onPressed: widget.scenes >= 2 ? generate : null,
                  icon: const Icon(Icons.movie_creation_outlined, size: 20),
                  label: Text(error.isEmpty ? 'Créer notre film' : 'Réessayer'),
                ),
                if (widget.scenes < 2)
                  const Text(
                    'Ajoute au moins deux photos à ce souvenir.',
                    textAlign: TextAlign.center,
                  ),
                const SizedBox(height: 10),
                const Text(
                  'Créé sur ton téléphone, rien que pour vous.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
