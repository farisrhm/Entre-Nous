import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../../../app/theme.dart';
import '../../../core/application/providers.dart';
import '../../../core/widgets/shared.dart';
import '../../story/film/memory_film_page.dart';
import '../../story/presentation/memory_gallery.dart';
import '../data/moment_store.dart';
import '../domain/moment.dart';

/// Replaced in tests; the real one opens the phone's camera only.
final momentCameraProvider = Provider<Future<Uint8List?> Function()>(
  (ref) => () async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.camera,
      maxWidth: 2400,
      maxHeight: 2400,
      imageQuality: 90,
      requestFullMetadata: false,
    );
    return file?.readAsBytes();
  },
);

class MomentsPage extends ConsumerStatefulWidget {
  const MomentsPage({super.key});
  @override
  ConsumerState<MomentsPage> createState() => _MomentsPageState();
}

class _MomentsPageState extends ConsumerState<MomentsPage>
    with WidgetsBindingObserver {
  Timer? timer;
  Uint8List? taken;
  String? takenDay, uploaded;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    timer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        refresh();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refresh();
  }

  void refresh() {
    if (mounted && !busy) ref.invalidate(momentsProvider);
  }

  void discard() {
    taken = null;
    takenDay = null;
    uploaded = null;
  }

  Future<void> shoot(Moment moment) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final bytes = await ref.read(momentCameraProvider)();
      if (bytes != null && mounted) {
        setState(() {
          discard();
          taken = bytes;
          takenDay = moment.id;
        });
      }
    } on PlatformException catch (e) {
      if (mounted) {
        showError(
          context,
          e.code.startsWith('camera_access')
              ? 'Autorise l’appareil photo dans Réglages iPhone → Jusqu’à Nous, puis réessaie.'
              : 'L’appareil photo n’a pas pu s’ouvrir. Réessaie.',
        );
      }
    } catch (_) {
      if (mounted) {
        showError(context, 'L’appareil photo n’a pas pu s’ouvrir. Réessaie.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> send() async {
    final bytes = taken, day = takenDay;
    if (busy || bytes == null || day == null) return;
    setState(() => busy = true);
    final store = ref.read(momentStoreProvider);
    try {
      // A retry after a lost connection does not upload the photo again.
      uploaded ??= await store.upload(
        bytes,
        bytes.length > 1 && bytes[0] == 0x89 && bytes[1] == 0x50
            ? 'png'
            : 'jpeg',
      );
      await store.send(day, uploaded!);
      if (!mounted) return;
      discard();
      ref.invalidate(momentsProvider);
      // Keep the button busy until the new state is on screen.
      await ref
          .read(momentsProvider.future)
          .then<void>((_) {}, onError: (_) {});
    } on MomentClosed {
      if (!mounted) return;
      discard();
      ref.invalidate(momentsProvider);
      showError(context, 'Cet instant est terminé : le suivant a commencé.');
    } catch (_) {
      if (mounted) {
        showError(
          context,
          'Ta photo n’est pas partie. Vérifie ta connexion et réessaie.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void film(String title, List<String> photos) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => MemoryFilmPage(title: title, photos: photos, pairs: true),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(momentsProvider);
    return Scaffold(
      appBar: AppBar(
        // Opened from a notification, there is no page underneath.
        leading: Navigator.of(context).canPop()
            ? null
            : BackButton(onPressed: () => context.go('/universe')),
        title: const Text('L’instant de nous'),
      ),
      body: SafeArea(
        child: state.hasValue
            ? RefreshIndicator(
                onRefresh: () => ref.refresh(momentsProvider.future),
                child: PageBody(children: content(state.value)),
              )
            : state.hasError
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Vos instants n’ont pas pu être chargés.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                    TextButton(
                      onPressed: refresh,
                      child: const Text('Réessayer'),
                    ),
                  ],
                ),
              )
            : const Center(child: CircularProgressIndicator()),
      ),
    );
  }

  List<Widget> content(List<Moment>? moments) {
    final repo = ref.watch(repositoryProvider);
    final partner =
        repo.members.where((m) => m.id != repo.userId).firstOrNull?.name ??
        'ta moitié';
    const heading = SectionHeading(
      'UNE FOIS PAR JOUR',
      'Une heure surprise.\nDeux regards.',
      'Au signal, prenez chacun une photo, là où vous êtes. La sienne se dévoile quand tu as envoyé la tienne.',
    );
    if (moments == null || moments.isEmpty) {
      return [
        heading,
        Paper(
          child: Text(
            moments == null
                ? 'Cet espace ouvrira très bientôt.'
                : 'Votre premier instant approche… Le signal arrive entre 10 h et 21 h, sans prévenir.',
            textAlign: TextAlign.center,
          ),
        ),
      ];
    }
    final current = moments.first;
    final months = <String, List<Moment>>{};
    for (final m in moments.where((m) => m.mine != null)) {
      (months[m.id.substring(0, 7)] ??= []).add(m);
    }
    final all = Moment.filmPhotos(moments);
    return [
      heading,
      currentCard(current, partner),
      if (current.mine != null) ...[
        const SizedBox(height: 14),
        Text(
          current.day.isBefore(Moment.last)
              ? 'Le prochain signal arrivera sans prévenir, entre 10 h et 21 h.'
              : 'C’était votre dernier instant avant le grand oui.',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12),
        ),
      ],
      for (final month in months.values.where(
        (m) => m.any((x) => x != current) || Moment.filmPhotos(m).length >= 4,
      )) ...[
        const SizedBox(height: 36),
        Eyebrow(DateFormat('MMMM yyyy', 'fr').format(month.first.day)),
        const SizedBox(height: 16),
        filmButton(
          'Le film de ${DateFormat('MMMM', 'fr').format(month.first.day)}',
          Moment.filmPhotos(month),
        ),
        for (final m in month)
          if (m != current) ...[
            Text(date(m), style: const TextStyle(fontSize: 12)),
            const SizedBox(height: 8),
            pair(m, partner, missed: true),
            const SizedBox(height: 22),
          ],
      ],
      if (months.length > 1) ...[
        const SizedBox(height: 12),
        filmButton('Tous nos instants', all),
      ],
    ];
  }

  Widget filmButton(String title, List<String> photos) => photos.length < 4
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: OutlinedButton.icon(
            onPressed: () => film(title, photos),
            icon: const Icon(Icons.movie_creation_outlined, size: 20),
            label: Text(title),
          ),
        );

  String date(Moment m) => DateFormat(
    m.day.day == 1 ? "EEEE d'er' MMMM" : 'EEEE d MMMM',
    'fr',
  ).format(m.day);

  Widget currentCard(Moment m, String partner) {
    if (m.mine != null) {
      return Column(
        children: [
          Eyebrow(date(m)),
          const SizedBox(height: 14),
          pair(m, partner),
        ],
      );
    }
    final bytes = takenDay == m.id ? taken : null;
    return Paper(
      color: Palette.forest,
      child: Column(
        children: [
          Eyebrow(date(m), color: Palette.ivory),
          const SizedBox(height: 18),
          if (bytes != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.memory(bytes, height: 320, fit: BoxFit.contain),
            )
          else ...[
            const Icon(
              Icons.photo_camera_outlined,
              color: Palette.gold,
              size: 48,
            ),
            const SizedBox(height: 18),
            Text(
              m.partnerSent
                  ? 'La photo ${RegExp('^[aeiouyhéè]', caseSensitive: false).hasMatch(partner) ? 'd’' : 'de '}$partner\nt’attend. À toi !'
                  : 'C’est l’instant.\nQue vois-tu, là ?',
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.headlineMedium!.copyWith(color: Palette.ivory),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: Palette.gold,
              foregroundColor: Palette.forest,
            ),
            onPressed: busy ? null : () => bytes == null ? shoot(m) : send(),
            icon: Icon(bytes == null ? Icons.photo_camera : Icons.favorite),
            label: Text(
              busy
                  ? 'Un instant…'
                  : bytes == null
                  ? 'Prendre ma photo'
                  : 'Envoyer',
            ),
          ),
          if (bytes != null)
            TextButton(
              onPressed: busy ? null : () => shoot(m),
              child: const Text(
                'Reprendre',
                style: TextStyle(color: Palette.ivory),
              ),
            ),
          const SizedBox(height: 10),
          Text(
            bytes == null
                ? 'Ouvert jusqu’au prochain signal.'
                : 'Une fois envoyée, elle ne change plus.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Palette.ivory, fontSize: 11),
          ),
        ],
      ),
    );
  }

  Widget pair(Moment m, String partner, {bool missed = false}) => Row(
    children: [
      for (final (i, name, photo) in [
        (0, 'Toi', m.mine),
        (1, partner, m.theirs),
      ]) ...[
        if (i == 1) const SizedBox(width: 10),
        Expanded(
          child: Column(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: photo != null
                    ? InkWell(
                        onTap: () => showMemoryGallery(
                          context,
                          m.photos,
                          date(m),
                          initialIndex: i,
                        ),
                        child: Photo(photo, height: 220),
                      )
                    : Container(
                        height: 220,
                        width: double.infinity,
                        color: Palette.cream,
                        padding: const EdgeInsets.all(12),
                        alignment: Alignment.center,
                        child: Text(
                          missed
                              ? 'Instant manqué'
                              : 'Sa photo apparaîtra ici dès son envoi.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
              ),
              const SizedBox(height: 6),
              Text(name, style: const TextStyle(fontSize: 12)),
            ],
          ),
        ),
      ],
    ],
  );
}
