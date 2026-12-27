import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/application/providers.dart';
import '../../../core/data/supabase_wedding_repository.dart';
import '../domain/calendar_surprise.dart';

final surpriseStoreProvider = Provider<SurpriseStore>((ref) {
  ref.watch(authRevisionProvider);
  final repo = ref.watch(repositoryProvider);
  return SurpriseStore(
    ref.watch(preferencesProvider),
    repo is SupabaseWeddingRepository ? repo.client : null,
  );
});

final preparedSurprisesProvider =
    FutureProvider.autoDispose<Map<int, CalendarSurprise>>(
      (ref) => ref.watch(surpriseStoreProvider).list(),
    );

/// The server enforces this rule too; here it only hides the preparation page.
bool canPrepareSurprises(WidgetRef ref) {
  final repo = ref.watch(repositoryProvider);
  return repo is SupabaseWeddingRepository &&
      repo.members.any(
        (m) => m.id == repo.userId && m.name.trim().toLowerCase() == 'faris',
      );
}

class SurpriseStore {
  static const _table = 'calendar_surprises';
  static const _timeout = Duration(seconds: 10);
  final SharedPreferences prefs;
  final SupabaseClient? client;
  const SurpriseStore(this.prefs, this.client);

  String _key(int day) =>
      'calendar-surprise.v1.${client?.auth.currentUser?.id}.$day';

  /// Null when the envelope keeps the content built into the app. Offline, the
  /// last version read is used; without one, the error is left to the caller.
  Future<CalendarSurprise?> find(int day) async {
    final client = this.client;
    if (client == null) return null;
    try {
      // maybeSingle() would hide the server's error code behind a plain 404.
      final rows = await client
          .from(_table)
          .select()
          .eq('day', day)
          // Fall back to the saved copy at once instead of retrying for 7 s.
          .retry(enabled: false)
          .timeout(_timeout);
      if (rows.isEmpty) {
        await prefs.remove(_key(day));
        return null;
      }
      final surprise = CalendarSurprise.fromJson(rows.first);
      await prefs.setString(_key(day), jsonEncode(surprise.toJson()));
      return surprise;
    } catch (e) {
      // The app may be installed before the migration is applied.
      if (e is PostgrestException &&
          (e.code == 'PGRST205' || e.code == '42P01')) {
        return null;
      }
      final cached = prefs.getString(_key(day));
      if (cached == null) rethrow;
      return CalendarSurprise.fromJson(
        jsonDecode(cached) as Map<String, dynamic>,
      );
    }
  }

  Future<Map<int, CalendarSurprise>> list() async {
    final rows = await _cloud.from(_table).select().timeout(_timeout);
    return {
      for (final row in rows)
        (row['day'] as num).toInt(): CalendarSurprise.fromJson(row),
    };
  }

  Future<void> save(CalendarSurprise surprise) => _cloud
      .rpc(
        'save_calendar_surprise',
        params: {
          for (final field in surprise.toJson().entries)
            'p_${field.key}': field.value,
        },
      )
      .timeout(_timeout);

  Future<void> reset(int day) => _cloud
      .rpc('reset_calendar_surprise', params: {'p_day': day})
      .timeout(_timeout);

  SupabaseClient get _cloud =>
      client ?? (throw StateError('Votre espace Supabase est nécessaire.'));
}
