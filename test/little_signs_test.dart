import 'package:flutter_test/flutter_test.dart';
import 'package:jusqua_nous/features/signs/domain/little_sign.dart';
import 'package:jusqua_nous/features/signs/data/sign_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'records pauses and interpolates movements without connecting strokes',
    () {
      final r = SignRecorder();
      r.begin(const Offset(.1, .2), 9000);
      r.add(const Offset(.5, .4), 9400);
      r.end();
      r.begin(const Offset(.8, .8), 12000);
      r.add(const Offset(.9, .9), 12300);
      r.end();
      final g = SignGesture.fromJson(r.gesture.toJson());
      expect(g.strokes[1].first.ms, 3000);
      expect(g.duration, 3300);
      expect(g.visibleAt(-1), isEmpty);
      expect(
        (g.visibleAt(200).single.last - const Offset(.3, .3)).distance,
        lessThan(0.000001),
      );
      expect(g.visibleAt(2800).length, 1);
      expect(g.visibleAt(3150).length, 2);
      expect(g.visibleAt(4000).last.last, const Offset(.9, .9));
    },
  );
  test('single tap, clamping, canceled pointer, undo, restored draft', () {
    final r = SignRecorder();
    r.begin(const Offset(-1, 2), 50);
    r.end();
    expect(r.gesture.strokes.single.single.toJson(), [0.0, 1.0, 0]);
    r.begin(const Offset(.5, .5), 300);
    expect(r.begin(const Offset(.2, .2), 400), false);
    r.cancel();
    expect(r.gesture.strokes.length, 1);
    r.undo();
    expect(r.gesture.isEmpty, true);
    r.begin(const Offset(.3, .4), 1000);
    r.add(const Offset(.4, .4), 1400);
    r.end();
    final resumed = SignRecorder(r.gesture);
    resumed.begin(const Offset(.6, .4), 50);
    resumed.add(const Offset(.7, .4), 250);
    resumed.end();
    expect(resumed.gesture.duration, 600);
  });
  test('point budget is bounded and malformed coordinates rejected', () {
    final r = SignRecorder();
    r.begin(Offset.zero, 0);
    for (var i = 1; i < 6100; i++) {
      r.add(const Offset(.5, .5), i);
    }
    r.end();
    expect(r.gesture.pointCount, 6000);
    expect(r.full, true);
    expect(
      () => SignGesture.fromJson({
        'version': 1,
        'strokes': [
          [
            [2, 0, 0],
          ],
        ],
      }),
      throwsFormatException,
    );
  });
  test(
    'draft persists exact timings, pending state, favorite and idempotent send',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = SignStore(prefs, null);
      const g = SignGesture([
        [SignPoint(.2, .3, 0), SignPoint(.3, .4, 250)],
        [SignPoint(.5, .5, 2500)],
      ]);
      final id = newSignId();
      await store.saveDraft(null, id, g, pending: true);
      final recovered = SignStore(prefs, null).draft(null)!;
      expect(recovered['pending'], true);
      expect(recovered['gesture'], g.toJson());
      await store.send(id, g);
      await store.send(id, g);
      expect((await store.list(0)).length, 1);
      await store.favorite(id, true);
      expect((await store.list(0, favorites: true)).single.id, id);
      await store.favorite(id, false);
      expect(await store.list(0, favorites: true), isEmpty);
      await store.clearDraft(null);
      expect(store.draft(null), null);
    },
  );
}
