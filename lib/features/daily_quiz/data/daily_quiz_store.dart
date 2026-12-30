import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/application/providers.dart';
import '../../../core/data/supabase_wedding_repository.dart';
import '../domain/daily_quiz.dart';

final dailyQuizStoreProvider = Provider<DailyQuizStore>((ref) {
  ref.watch(authRevisionProvider);
  final repo = ref.watch(repositoryProvider);
  return DailyQuizStore(
    ref.watch(preferencesProvider),
    repo is SupabaseWeddingRepository ? repo.client : null,
  );
});

class DailyQuizStore {
  final SharedPreferences prefs;
  final SupabaseClient? client;
  DailyQuizStore(this.prefs, this.client);
  String get userId => client?.auth.currentUser?.id ?? 'local';
  SupabaseClient get _client {
    if (client?.auth.currentSession == null) {
      throw StateError(
        'Connecte-toi à votre espace pour découvrir votre quiz commun.',
      );
    }
    return client!;
  }

  String key(String day) => 'daily-quiz.draft.v1.$userId.$day';
  Map<String, dynamic>? draft(String day) {
    try {
      final raw = prefs.getString(key(day));
      return raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<void> putDraft(String day, List<int?> answers, int version) async {
    if (!await prefs.setString(
      key(day),
      jsonEncode({'answers': answers, 'version': version}),
    )) {
      throw StateError(
        'Impossible de conserver ta progression sur ce téléphone.',
      );
    }
  }

  Future<void> clearDraft(String day) => prefs.remove(key(day));
  bool seen(String day) =>
      prefs.getBool('daily-quiz.seen.v1.$userId.$day') ?? false;
  Future<void> markSeen(String day) =>
      prefs.setBool('daily-quiz.seen.v1.$userId.$day', true);
  Future<DailyQuiz> get([String? day]) async {
    final cache = 'daily-quiz.cache.v1.$userId.${day ?? 'today'}';
    try {
      final data = Map<String, dynamic>.from(
        await _client
            .rpc('daily_quiz_get', params: {'p_day': day})
            .timeout(const Duration(seconds: 15)),
      );
      await prefs.setString(cache, jsonEncode(data));
      await prefs.setString(
        'daily-quiz.cache.v1.$userId.${data['day']}',
        jsonEncode(data),
      );
      return DailyQuiz.fromJson(data);
    } catch (_) {
      final raw = prefs.getString(cache);
      if (raw == null) rethrow;
      return DailyQuiz.fromJson(jsonDecode(raw), offline: true);
    }
  }

  Future<DailyQuiz> save(
    String day,
    List<int?> answers,
    int version, {
    bool submit = false,
  }) async {
    final data = Map<String, dynamic>.from(
      await _client
          .rpc(
            'daily_quiz_save',
            params: {
              'p_day': day,
              'p_answers': answers,
              'p_version': version,
              'p_submit': submit,
            },
          )
          .timeout(const Duration(seconds: 15)),
    );
    await prefs.setString('daily-quiz.cache.v1.$userId.$day', jsonEncode(data));
    return DailyQuiz.fromJson(data);
  }

  Future<(List<DailyQuiz>, bool)> history(int page) async {
    final data = Map<String, dynamic>.from(
      await _client
          .rpc('daily_quiz_history', params: {'p_page': page})
          .timeout(const Duration(seconds: 15)),
    );
    return (
      (data['days'] as List).map((q) => DailyQuiz.fromJson(q)).toList(),
      data['has_more'] == true,
    );
  }
}
