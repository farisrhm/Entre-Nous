import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:jusqua_nous/core/notifications/push_service.dart';
import 'package:jusqua_nous/core/application/providers.dart';
import 'package:jusqua_nous/core/data/local_wedding_repository.dart';
import 'package:jusqua_nous/core/notifications/notification_settings.dart';

class SettingsClient implements SupabaseClient {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError("UI-only test client");
}

class SettingsPush extends PushService {
  SettingsPush(super.client) {
    preferences = {...preferences, 'enabled': true};
  }
  @override
  Future<void> refresh({bool background = false}) async {}
  @override
  Future<void> setCategory(String category, bool enabled) async {
    preferences[category] = enabled;
    notifyListeners();
  }

  @override
  Future<void> setReminderTime(String category, String time) async {
    reminderTimes['${category}_reminder_time'] = time;
    notifyListeners();
  }
}

void main() {
  testWidgets(
    'local builds explain notification unavailability instead of hiding the section',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(LocalWeddingRepository(prefs)),
          ],
          child: const MaterialApp(
            home: Scaffold(body: NotificationSettingsPanel()),
          ),
        ),
      );
      expect(find.text('Notifications'), findsOneWidget);
      expect(
        find.textContaining('Cette version n’utilise pas'),
        findsOneWidget,
      );
      expect(find.byType(SwitchListTile), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'daily reminders can be independently enabled and their time picker opens on a small screen',
    (tester) async {
      final service = SettingsPush(SettingsClient());
      addTearDown(service.dispose);
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [pushServiceProvider.overrideWithValue(service)],
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: NotificationSettingsPanel(),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.scrollUntilVisible(find.text('Rappel du quiz'), 200);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rappel du quiz'));
      await tester.pumpAndSettle();
      expect(service.preferences['quiz_reminder'], true);
      expect(service.preferences['cinema_reminder'], false);
      await tester.ensureVisible(find.text('20:00'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('20:00'));
      await tester.pumpAndSettle();
      expect(find.byType(TimePickerDialog), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
    },
  );
}
