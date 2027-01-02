import 'package:flutter_test/flutter_test.dart';
import 'package:jusqua_nous/core/notifications/push_service.dart';

void main() {
  test(
    'push navigation accepts only supported content ids, never arbitrary links',
    () {
      final target = PushTarget.parse({
        'recipientId': 'alyssa',
        'notificationId': 'event',
        'kind': 'dua',
        'entryId': 'dua-1',
      });
      expect(target!.path, '/universe/dua');
      expect(target.recipientId, 'alyssa');
      expect(
        PushTarget.parse({
          'recipientId': 'alyssa',
          'notificationId': 'event',
          'kind': 'memory',
          'entryId': '../../settings',
        }),
        isNull,
      );
      expect(
        PushTarget.parse({
          'recipientId': 'alyssa',
          'notificationId': 'event',
          'kind': 'https://example.com',
          'entryId': '1',
        }),
        isNull,
      );
      expect(PushTarget.parse({}), isNull);
      for (final (kind, id, path) in [
        ('quiz', '2026-12-18', '/universe/quiz?day=2026-12-18'),
        ('cinema', '-123', '/universe/cinema'),
        ('moment', '2026-12-29', '/universe/moments'),
        (
          'word_game',
          '8f14e45f-ceea-4672-a5b1-1b2c3d4e5f60',
          '/universe/word-game/8f14e45f-ceea-4672-a5b1-1b2c3d4e5f60',
        ),
      ]) {
        expect(
          PushTarget.parse({
            'recipientId': 'faris',
            'notificationId': 'new-event',
            'kind': kind,
            'entryId': id,
          })!.path,
          path,
        );
      }
    },
  );
}
