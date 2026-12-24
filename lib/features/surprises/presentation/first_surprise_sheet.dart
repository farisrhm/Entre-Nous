import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../app/theme.dart';
import '../domain/first_surprise.dart';

Future<void> showFirstSurprise(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Palette.ivory,
      builder: (_) => const FirstSurpriseSheet(),
    );

class FirstSurpriseSheet extends StatefulWidget {
  final String letterUrl;
  final Future<bool> Function(Uri)? openLink;
  const FirstSurpriseSheet({
    super.key,
    this.letterUrl = FirstSurprise.letterUrl,
    this.openLink,
  });

  @override
  State<FirstSurpriseSheet> createState() => _FirstSurpriseSheetState();
}

class _FirstSurpriseSheetState extends State<FirstSurpriseSheet> {
  bool opening = false;
  String? error;

  Future<void> open(Uri url) async {
    if (opening) return;
    setState(() {
      opening = true;
      error = null;
    });
    try {
      final opened =
          await (widget.openLink?.call(url) ??
                  launchUrl(url, mode: LaunchMode.externalApplication))
              .timeout(const Duration(seconds: 15));
      if (!opened) throw StateError('Cannot open letter');
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'La lettre n’a pas pu s’ouvrir. Tu peux réessayer dans quelques instants.',
        );
      }
    } finally {
      if (mounted) setState(() => opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final url = FirstSurprise.parseUrl(widget.letterUrl);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(28, 12, 28, 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(
              Icons.local_florist_outlined,
              color: Palette.gold,
              size: 36,
            ),
            const SizedBox(height: 22),
            Text(
              FirstSurprise.title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 24),
            const Text(FirstSurprise.message, style: TextStyle(height: 1.9)),
            const SizedBox(height: 28),
            if (url == null)
              const Text(
                'Ta lettre se prépare encore avec amour. Reviens bientôt la découvrir.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Palette.forest, height: 1.7),
              )
            else
              FilledButton.icon(
                onPressed: opening ? null : () => open(url),
                icon: const Icon(Icons.mail_outline_rounded, size: 20),
                label: Text(opening ? 'Ouverture…' : 'Découvrir ma lettre'),
              ),
            if (error != null) ...[
              const SizedBox(height: 16),
              Semantics(
                liveRegion: true,
                child: Text(error!, textAlign: TextAlign.center),
              ),
            ],
            const SizedBox(height: 16),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Refermer'),
            ),
          ],
        ),
      ),
    );
  }
}
