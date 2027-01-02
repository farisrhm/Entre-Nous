import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../app/theme.dart';
import '../domain/word_game.dart';

/// Les cases du mot, regroupées par mot pour ne jamais couper au milieu.
class WordBoard extends StatelessWidget {
  final List<String?> cells;

  /// Lettre affichée sans avoir été trouvée : plus discrète, soulignée d’or.
  final bool Function(String cell) faded;
  final bool still;
  const WordBoard({
    super.key,
    required this.cells,
    required this.faded,
    this.still = false,
  });

  static const _longest = 13;

  List<List<String?>> get _groups {
    final groups = <List<String?>>[[]];
    for (final c in cells) {
      if (c == ' ') {
        groups.add([]);
        continue;
      }
      if (groups.last.length == _longest) groups.add([]);
      groups.last.add(c);
      if (c == '-') groups.add([]);
    }
    return groups.where((g) => g.isNotEmpty).toList();
  }

  @override
  Widget build(BuildContext context) {
    final groups = _groups;
    final longest = groups.fold(1, (n, g) => math.max(n, g.length));
    return Semantics(
      container: true,
      label:
          'Mot : ${cells.map((c) => c == null
              ? 'lettre cachée'
              : c == ' '
              ? 'espace'
              : c).join(', ')}',
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, box) {
            final width = math.min(34.0, box.maxWidth / longest - 4);
            return Wrap(
              alignment: WrapAlignment.center,
              spacing: width * .6,
              runSpacing: 12,
              children: [
                for (final group in groups)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [for (final c in group) _cell(context, c, width)],
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _cell(BuildContext context, String? cell, double width) {
    final letter = cell == null || isLetter(cell);
    final pale = cell != null && faded(cell);
    return Container(
      width: letter ? width : width * .55,
      height: width * 1.35,
      margin: const EdgeInsets.symmetric(horizontal: 2),
      alignment: Alignment.center,
      decoration: letter
          ? BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  width: 2,
                  color: pale ? Palette.gold : Palette.forest,
                ),
              ),
            )
          : null,
      child: AnimatedSwitcher(
        duration: still ? Duration.zero : const Duration(milliseconds: 380),
        switchInCurve: Curves.easeOutBack,
        transitionBuilder: (child, animation) =>
            ScaleTransition(scale: animation, child: child),
        child: cell == null
            ? const SizedBox.shrink()
            : FittedBox(
                key: ValueKey(cell),
                child: Text(
                  cell.toUpperCase(),
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                    fontFamily: 'Cormorant Garamond',
                    fontSize: width * .95,
                    height: 1.1,
                    fontWeight: FontWeight.w600,
                    color: pale
                        ? Palette.brown.withValues(alpha: .6)
                        : Palette.forest,
                  ),
                ),
              ),
      ),
    );
  }
}

class WordKeyboard extends StatelessWidget {
  final WordGame game;

  /// Lettre en route vers le serveur.
  final String? pending;
  final ValueChanged<String> onLetter;
  const WordKeyboard({
    super.key,
    required this.game,
    required this.onLetter,
    this.pending,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final width = math.min(44.0, box.maxWidth / 10);
      return Column(
        children: [
          for (final row in const ['AZERTYUIOP', 'QSDFGHJKLM', 'WXCVBN'])
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final l in row.split(''))
                  SizedBox(width: width, height: 52, child: _key(l)),
              ],
            ),
        ],
      );
    },
  );

  Widget _key(String l) {
    final tried = game.letters.contains(l), found = game.found(l);
    final wrong = tried && !found;
    return Semantics(
      button: true,
      enabled: !tried && pending == null,
      label: found
          ? '$l, trouvée'
          : wrong
          ? '$l, absente'
          : l,
      excludeSemantics: true,
      onTap: tried || pending != null ? null : () => onLetter(l),
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Material(
          color: found
              ? Palette.forest
              : pending == l
              ? Palette.gold
              : wrong
              ? Colors.transparent
              : Colors.white.withValues(alpha: .75),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(9),
            side: BorderSide(
              color: Palette.gold.withValues(alpha: wrong ? .2 : .45),
            ),
          ),
          child: InkWell(
            customBorder: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(9),
            ),
            onTap: tried || pending != null ? null : () => onLetter(l),
            child: Center(
              child: Text(
                l,
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  fontSize: 17,
                  height: 1,
                  fontWeight: FontWeight.w600,
                  decoration: wrong ? TextDecoration.lineThrough : null,
                  color: found
                      ? Palette.ivory
                      : wrong
                      ? Palette.brown.withValues(alpha: .4)
                      : Palette.forest,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
