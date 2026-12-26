import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:jusqua_nous/features/surprises/data/sweet_word_player.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Real M4A voices finish, stop and play again on the native player',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(child: Text('Vérification des mots doux')),
          ),
        ),
      );
      final words = await loadAvailableSweetWords();
      expect(words, hasLength(8));
      final player = LocalSweetWordPlayer();
      try {
        for (final word in words) {
          final elapsed = Stopwatch()..start();
          await player.play(word.asset).timeout(const Duration(seconds: 20));
          expect(
            elapsed.elapsedMilliseconds,
            greaterThan(300),
            reason: '${word.asset} must actually play, not return immediately',
          );
        }
        final interrupted = player.play(words.first.asset);
        await Future<void>.delayed(const Duration(milliseconds: 350));
        await player.stop();
        await interrupted.timeout(const Duration(seconds: 15));
        await player
            .play(words.last.asset)
            .timeout(const Duration(seconds: 20));
      } finally {
        await player.dispose();
      }
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
