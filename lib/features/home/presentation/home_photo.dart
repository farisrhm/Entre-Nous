import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/theme.dart';
import '../../../core/application/providers.dart';
import '../../../core/data/supabase_wedding_repository.dart';
import '../../../core/widgets/shared.dart';
import '../data/home_photos.dart';

/// The couple's photo for this spot, or [daily] when there is none.
class HomePhoto extends ConsumerWidget {
  final HomeSpot spot;
  final String daily;
  final double? height;
  const HomePhoto(this.spot, {super.key, required this.daily, this.height});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final source = ref.watch(homePhotosProvider)[spot];
    if (source == null) return Photo(daily, height: height);
    final photo = ref.watch(homePhotoBytesProvider(source));
    final bytes = photo.value;
    if (bytes != null) {
      return Image.memory(
        bytes,
        height: height,
        width: double.infinity,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => Photo(daily, height: height),
      );
    }
    if (photo.hasError) return Photo(daily, height: height);
    return Container(
      height: height,
      width: double.infinity,
      color: Palette.sage,
    );
  }
}

class HomePhotosPanel extends ConsumerStatefulWidget {
  const HomePhotosPanel({super.key});
  @override
  ConsumerState<HomePhotosPanel> createState() => _HomePhotosPanelState();
}

class _HomePhotosPanelState extends ConsumerState<HomePhotosPanel> {
  HomeSpot? busy;

  Future<void> run(HomeSpot spot, Future<bool> Function() action) async {
    if (busy != null) return;
    setState(() => busy = spot);
    try {
      if (await action() && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('L’accueil est à jour pour vous deux.')),
        );
      }
    } on HomePhotosUnavailable {
      if (mounted) {
        showError(context, 'Le choix des photos ouvrira très bientôt.');
      }
    } on FormatException catch (e) {
      if (mounted) showError(context, e.message);
    } catch (_) {
      if (mounted) {
        showError(context, 'La photo n’a pas pu être changée. Réessaie.');
      }
    } finally {
      if (mounted) setState(() => busy = null);
    }
  }

  Future<void> change(HomeSpot spot) => run(spot, () async {
    final bytes = await ref.read(homePhotoPickerProvider)();
    if (bytes == null || !mounted) return false;
    await ref.read(homePhotosProvider.notifier).replace(spot, bytes);
    return true;
  });

  Future<void> reset(HomeSpot spot) => run(spot, () async {
    await ref.read(homePhotosProvider.notifier).reset(spot);
    return true;
  });

  @override
  Widget build(BuildContext context) {
    if (ref.watch(repositoryProvider) is! SupabaseWeddingRepository) {
      return const SizedBox.shrink();
    }
    final photos = ref.watch(homePhotosProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 20),
        Text(
          'Photos de l’accueil',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 6),
        const Text('Le changement est immédiat et visible par vous deux.'),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (spot, title, daily) in const [
              (HomeSpot.hero, 'En haut', 'asset:assets/images/home_1.jpg'),
              (HomeSpot.bottom, 'En bas', 'asset:assets/images/bottom_1.jpg'),
            ]) ...[
              if (spot == HomeSpot.bottom) const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: HomePhoto(spot, daily: daily, height: 150),
                    ),
                    const SizedBox(height: 10),
                    Text(title, textAlign: TextAlign.center),
                    Text(
                      photos[spot] == null
                          ? 'Change chaque jour'
                          : 'Votre photo',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    TextButton(
                      key: ValueKey('change-${spot.name}'),
                      onPressed: busy == null ? () => change(spot) : null,
                      child: Text(busy == spot ? 'Un instant…' : 'Choisir'),
                    ),
                    if (photos[spot] != null)
                      TextButton(
                        key: ValueKey('reset-${spot.name}'),
                        onPressed: busy == null ? () => reset(spot) : null,
                        child: const Text('Rétablir'),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}
