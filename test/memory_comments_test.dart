import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jusqua_nous/app/theme.dart';
import 'package:jusqua_nous/core/application/providers.dart';
import 'package:jusqua_nous/core/data/local_wedding_repository.dart';
import 'package:jusqua_nous/features/story/data/memory_comment_store.dart';
import 'package:jusqua_nous/features/story/domain/memory_comment.dart';
import 'package:jusqua_nous/features/story/presentation/memory_comments.dart';

class FailingComments extends MemoryCommentStore {
  FailingComments(SharedPreferences prefs) : super(prefs, null);
  bool fail = true;
  final ids = <String>[];
  @override
  Future<void> save(
    String id,
    String memoryId,
    String text, {
    int version = 0,
  }) async {
    ids.add(id);
    if (fail) throw StateError('offline');
    return super.save(id, memoryId, text, version: version);
  }
}

void main() {
  setUpAll(() => initializeDateFormatting('fr'));
  test(
    'local store isolates memories, paginates, retries and protects version',
    () async {
      SharedPreferences.setMockInitialValues({});
      final store = MemoryCommentStore(
        await SharedPreferences.getInstance(),
        null,
      );
      final id = newCommentId();
      await store.save(id, 'm', 'Bonjour');
      await store.save(id, 'm', 'Bonjour');
      expect((await store.list('m', 0)).length, 1);
      expect(await store.list('other', 0), isEmpty);
      await store.save(id, 'm', 'Modifié', version: 1);
      await store.save(id, 'm', 'Modifié', version: 1);
      await expectLater(
        store.save(id, 'm', 'Périmé', version: 1),
        throwsStateError,
      );
      await expectLater(
        store.save(newCommentId(), 'm', '  '),
        throwsFormatException,
      );
      for (var i = 0; i < 24; i++) {
        await store.save(newCommentId(), 'm', 'Message $i');
      }
      expect((await store.list('m', 0)).length, 20);
      expect((await store.list('m', 1)).length, 5);
      final comment = (await store.list('m', 1)).firstWhere((c) => c.id == id);
      await store.delete(comment);
      await store.delete(comment);
      await expectLater(
        store.save(id, 'm', 'Revient', version: 2),
        throwsStateError,
      );
    },
  );
  Future<void> mount(
    WidgetTester tester,
    MemoryCommentStore store,
    SharedPreferences prefs, {
    double scale = 1,
  }) async {
    tester.view.physicalSize = const Size(320, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          preferencesProvider.overrideWithValue(prefs),
          repositoryProvider.overrideWithValue(LocalWeddingRepository(prefs)),
          memoryCommentStoreProvider.overrideWithValue(store),
        ],
        child: MaterialApp(
          theme: weddingTheme(),
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(
              c,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            body: ListView(
              padding: const EdgeInsets.all(22),
              children: const [MemoryComments(memoryId: 'm')],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('write, edit and delete own comment; partner has no edit menu', (
    tester,
  ) async {
    final partner = MemoryComment(
      id: newCommentId(),
      memoryId: 'm',
      authorId: 'alyssa',
      body: 'Un moment précieux',
      version: 1,
      createdAt: DateTime.now(),
    );
    SharedPreferences.setMockInitialValues({
      MemoryCommentStore.localKey: jsonEncode([partner.toJson()]),
    });
    final prefs = await SharedPreferences.getInstance();
    final store = MemoryCommentStore(prefs, null);
    await mount(tester, store, prefs);
    expect(find.byTooltip('Options de mon commentaire'), findsNothing);
    await tester.ensureVisible(find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'Je m’en souviens');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Envoyer'));
    await tester.tap(find.text('Envoyer'));
    await tester.pumpAndSettle();
    expect((await store.list('m', 0)).length, 2);
    await tester.ensureVisible(find.byTooltip('Options de mon commentaire'));
    await tester.tap(find.byTooltip('Options de mon commentaire'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Modifier mon commentaire'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Je m’en souviens encore');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Enregistrer'));
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect((await store.list('m', 0)).last.body, 'Je m’en souviens encore');
    await tester.ensureVisible(find.byTooltip('Options de mon commentaire'));
    await tester.tap(find.byTooltip('Options de mon commentaire'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Supprimer mon commentaire'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Supprimer'));
    await tester.pumpAndSettle();
    expect((await store.list('m', 0)).single.authorId, 'alyssa');
    expect(tester.takeException(), null);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('failed send retains text and retries same id; large text fits', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = FailingComments(prefs);
    await mount(tester, store, prefs, scale: 1.6);
    await tester.ensureVisible(find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'Un petit mot');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Envoyer'));
    await tester.tap(find.text('Envoyer'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'Un petit mot',
    );
    store.fail = false;
    await tester.ensureVisible(find.text('Réessayer'));
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(store.ids.length, 2);
    expect(store.ids.toSet().length, 1);
    expect((await store.list('m', 0)).length, 1);
    expect(tester.takeException(), null);
    await tester.pumpWidget(const SizedBox());
  });
}
