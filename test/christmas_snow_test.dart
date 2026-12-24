import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jusqua_nous/core/widgets/christmas_snow.dart';

void main() {
  test('Snow is present only on 25 December 2026 in Paris', () {
    expect(isChristmasSnowDay(DateTime.parse('2026-12-24T22:59:59Z')), isFalse);
    expect(isChristmasSnowDay(DateTime.parse('2026-12-24T23:00:00Z')), isTrue);
    expect(isChristmasSnowDay(DateTime.parse('2026-12-25T22:59:59Z')), isTrue);
    expect(isChristmasSnowDay(DateTime.parse('2026-12-25T23:00:00Z')), isFalse);
    expect(isChristmasSnowDay(DateTime.parse('2027-12-25T12:00:00Z')), isFalse);
  });

  Widget scene({
    bool enabled = true,
    bool reduced = false,
    bool systemReduced = false,
    VoidCallback? onTap,
  }) => MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: systemReduced),
      child: SnowfallOverlay(
        enabled: enabled,
        reduceMotion: reduced,
        child: Scaffold(
          body: Center(
            child: TextButton(
              onPressed: onTap ?? () {},
              child: const Text('Ouvrir la surprise'),
            ),
          ),
        ),
      ),
    ),
  );

  testWidgets(
    'Snow leaves touch controls accessible and disposes at end of day',
    (tester) async {
      var taps = 0;
      await tester.pumpWidget(scene(onTap: () => taps++));
      await tester.pump(const Duration(seconds: 2));
      expect(find.byType(CustomPaint), findsWidgets);
      tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.paused,
      );
      await tester.pump(const Duration(seconds: 2));
      expect(tester.hasRunningAnimations, isFalse);
      tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      );
      await tester.pump();
      expect(tester.hasRunningAnimations, isTrue);
      await tester.tap(find.text('Ouvrir la surprise'));
      expect(taps, 1);
      await tester.pumpWidget(scene(enabled: false));
      await tester.pumpAndSettle();
      expect(tester.hasRunningAnimations, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Both reduced-motion settings suppress the snow animation', (
    tester,
  ) async {
    await tester.pumpWidget(scene(reduced: true));
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(scene(systemReduced: true));
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(scene());
    await tester.pump();
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });
}
