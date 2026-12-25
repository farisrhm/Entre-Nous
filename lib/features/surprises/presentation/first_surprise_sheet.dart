import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../app/theme.dart';
import '../domain/first_surprise.dart';
import '../domain/second_surprise.dart';

Future<void> showFirstSurprise(BuildContext context) =>
    _showSurprise(context, const FirstSurpriseSheet());

Future<void> showSecondSurprise(BuildContext context) =>
    _showSurprise(context, const FirstSurpriseSheet.second());

Future<void> _showSurprise(BuildContext context, Widget sheet) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Palette.ivory,
      builder: (_) => sheet,
    );

/// Presents a surprise hosted on its own web page, opened only on tap.
class FirstSurpriseSheet extends StatefulWidget {
  final String letterUrl;
  final String title;
  final String message;
  final String buttonLabel;
  final String errorMessage;
  final IconData icon;
  final IconData buttonIcon;
  final Future<bool> Function(Uri)? openLink;
  const FirstSurpriseSheet({
    super.key,
    this.letterUrl = FirstSurprise.letterUrl,
    this.openLink,
  }) : title = FirstSurprise.title,
       message = FirstSurprise.message,
       buttonLabel = 'Découvrir ma lettre',
       errorMessage =
           'La lettre n’a pas pu s’ouvrir. Tu peux réessayer dans quelques instants.',
       icon = Icons.local_florist_outlined,
       buttonIcon = Icons.mail_outline_rounded;

  const FirstSurpriseSheet.second({super.key, this.openLink})
    : letterUrl = SecondSurprise.url,
      title = SecondSurprise.title,
      message = SecondSurprise.message,
      buttonLabel = 'Entrer dans le château',
      errorMessage =
          'Le château n’a pas pu s’ouvrir. Tu peux réessayer dans quelques instants.',
      icon = Icons.castle_outlined,
      buttonIcon = Icons.key_outlined;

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
        setState(() => error = widget.errorMessage);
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
            Icon(widget.icon, color: Palette.gold, size: 36),
            const SizedBox(height: 22),
            Text(
              widget.title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 24),
            Text(widget.message, style: const TextStyle(height: 1.9)),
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
                icon: Icon(widget.buttonIcon, size: 20),
                label: Text(opening ? 'Ouverture…' : widget.buttonLabel),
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
