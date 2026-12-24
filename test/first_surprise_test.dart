import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jusqua_nous/app/theme.dart';
import 'package:jusqua_nous/features/surprises/domain/first_surprise.dart';
import 'package:jusqua_nous/features/surprises/presentation/first_surprise_sheet.dart';

void main() {
  test('Accepts only complete HTTPS destinations', () {
    for (final value in [
      '',
      'not a url',
      'http://example.com',
      'javascript:alert(1)',
      'https://',
      'https://user:pass@example.com',
    ]) {
      expect(FirstSurprise.parseUrl(value), isNull);
    }
    expect(
      FirstSurprise.parseUrl(' https://lettre.netlify.app/ '),
      Uri.parse('https://lettre.netlify.app/'),
    );
  });

  testWidgets('Unconfigured letter has no inactive discovery button', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: weddingTheme(),
        home: const Scaffold(body: FirstSurpriseSheet(letterUrl: '')),
      ),
    );
    expect(find.text(FirstSurprise.title), findsOneWidget);
    expect(find.textContaining('se prépare encore'), findsOneWidget);
    expect(find.text('Découvrir ma lettre'), findsNothing);
  });

  testWidgets(
    'Launch on tap only, prevent duplicates, allow retry and reopening',
    (tester) async {
      var result = Completer<bool>();
      final calls = <Uri>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: weddingTheme(),
          home: Scaffold(
            body: FirstSurpriseSheet(
              letterUrl: 'https://lettre.netlify.app',
              openLink: (url) {
                calls.add(url);
                return result.future;
              },
            ),
          ),
        ),
      );
      expect(calls, isEmpty);
      await tester.tap(find.text('Découvrir ma lettre'));
      await tester.pump();
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      result.complete(false);
      await tester.pumpAndSettle();
      expect(find.textContaining('n’a pas pu'), findsOneWidget);
      result = Completer<bool>();
      await tester.tap(find.text('Découvrir ma lettre'));
      result.complete(true);
      await tester.pumpAndSettle();
      expect(calls.length, 2);
      expect(find.textContaining('n’a pas pu'), findsNothing);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNotNull,
      );
    },
  );
}
