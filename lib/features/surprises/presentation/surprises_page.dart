import 'first_surprise_sheet.dart';
import 'sweet_words_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/application/providers.dart';
import '../../../core/widgets/shared.dart';
import '../../../app/theme.dart';
import '../../home/domain/wedding_clock.dart';
import '../data/surprise_store.dart';
import '../domain/calendar_surprise.dart';
import '../domain/sweet_words.dart';

const surpriseTexts = [
  'Quel est le souvenir de nous deux qui te fait toujours sourire ?',
  'Si je pouvais revivre une journée avec toi, laquelle choisirais-tu ?',
  'J’ai hâte de construire un foyer rempli de douceur avec toi.',
  'Ce soir, choisissons une chanson pour notre prochain slow.',
  'Promesse du jour : ne jamais cesser de te choisir.',
  'Ton rire reste mon endroit préféré.',
  'Un jour de moins à attendre, une vie entière à partager.',
];

/// Zero-based envelopes with a dedicated surprise shipped in the app.
const builtInEnvelopes = {0, 1, SweetWords.calendarIndex};

class SurprisesPage extends ConsumerStatefulWidget {
  const SurprisesPage({super.key});
  @override
  ConsumerState<SurprisesPage> createState() => _SurprisesPageState();
}

class _SurprisesPageState extends ConsumerState<SurprisesPage> {
  int? opening;

  /// Content prepared remotely wins over the content shipped in the app.
  Future<void> openEnvelope(int i) async {
    if (opening != null) return;
    setState(() => opening = i);
    CalendarSurprise? remote;
    try {
      remote = await ref.read(surpriseStoreProvider).find(i + 1);
    } catch (_) {
      // Do not pass a generic text off as the surprise that awaits online.
      if (!builtInEnvelopes.contains(i)) {
        if (mounted) {
          showError(
            context,
            'Ta surprise n’a pas pu être chargée. Vérifie ta connexion et réessaie.',
          );
        }
        return;
      }
    } finally {
      if (mounted) setState(() => opening = null);
    }
    if (!mounted) return;
    if (remote != null) return showCustomSurprise(context, remote);
    return switch (i) {
      0 => showFirstSurprise(context),
      1 => showSecondSurprise(context),
      SweetWords.calendarIndex => showSweetWords(
        context,
        reduceMotion: ref.read(settingsProvider).reduceMotion,
      ),
      _ => showReading(
        context,
        'Surprise nº ${i + 1}',
        surpriseTexts[i % surpriseTexts.length],
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(clockProvider).value ?? DateTime.now();
    final demo =
        ref.watch(settingsProvider).demo &&
        !ref.watch(repositoryProvider).isCloud;
    final count = demo ? 30 : unlockedSurprises(now);
    return PageBody(
      children: [
        const SectionHeading(
          '30 JOURS · 30 ATTENTIONS',
          'Un jour, une surprise',
          'Parce que l’attente aussi mérite d’être belle.',
        ),
        if (canPrepareSurprises(ref)) ...[
          OutlinedButton.icon(
            onPressed: () => context.push('/surprises/prepare'),
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: const Text('Préparer les enveloppes'),
          ),
          const SizedBox(height: 24),
        ],
        if (count == 0)
          const Paper(
            color: Palette.cream,
            child: Column(
              children: [
                Icon(Icons.local_florist_outlined, size: 34),
                SizedBox(height: 16),
                Eyebrow('LE CALENDRIER S’ÉVEILLERA LE'),
                SizedBox(height: 12),
                Text(
                  '25 décembre 2026',
                  style: TextStyle(
                    fontFamily: 'Cormorant Garamond',
                    fontSize: 30,
                  ),
                ),
                Text(
                  'En attendant, les enveloppes gardent précieusement leurs secrets.',
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        if (demo)
          const Text(
            'Toutes nos attentions sont prêtes à être découvertes.',
            textAlign: TextAlign.center,
          ),
        const SizedBox(height: 24),
        LayoutBuilder(
          builder: (context, c) => GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: 30,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: c.maxWidth > 600 ? 5 : 3,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: .79,
            ),
            itemBuilder: (context, i) {
              final open = i < count;
              return Semantics(
                label:
                    'Surprise ${i + 1}, ${open ? 'disponible' : 'verrouillée'}',
                button: true,
                child: InkWell(
                  onTap: open ? () => openEnvelope(i) : null,
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    decoration: BoxDecoration(
                      color: open ? Palette.cream : Palette.forest,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: Palette.gold.withValues(alpha: .35),
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        Text(
                          '${i + 1}'.padLeft(2, '0'),
                          style: TextStyle(
                            color: open ? Palette.forest : Palette.ivory,
                            fontFamily: 'Cormorant Garamond',
                            fontSize: 26,
                          ),
                        ),
                        if (opening == i)
                          const SizedBox.square(
                            dimension: 32,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        else
                          Icon(
                            open
                                ? Icons.mark_email_unread_outlined
                                : Icons.lock_outline,
                            color: Palette.gold,
                            size: 32,
                          ),
                        Text(
                          open ? 'À découvrir' : 'J–${30 - i}',
                          style: TextStyle(
                            fontSize: 10,
                            color: open ? Palette.forest : Palette.ivory,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
