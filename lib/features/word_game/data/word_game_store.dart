import 'dart:math';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/application/providers.dart';
import '../../../core/data/supabase_wedding_repository.dart';
import '../domain/word_game.dart';

final wordGameStoreProvider = Provider<WordGameStore>((ref) {
  ref.watch(authRevisionProvider);
  final repo = ref.watch(repositoryProvider);
  return WordGameStore(
    ref.watch(preferencesProvider),
    repo is SupabaseWeddingRepository ? repo.client : null,
  );
});

/// Parties en cours d’abord. Null tant que votre espace n’a pas encore ce jeu.
final wordGamesProvider = FutureProvider.autoDispose<List<WordGame>?>(
  (ref) => ref.watch(wordGameStoreProvider).list(),
  retry: (_, _) => null,
);

/// Une explication écrite par le serveur, à montrer telle quelle.
class WordGameRefused implements Exception {
  final String message;
  const WordGameRefused(this.message);
}

class WordGameStore {
  final SharedPreferences prefs;
  final SupabaseClient? client;
  const WordGameStore(this.prefs, this.client);

  Future<T> _call<T>(String name, [Map<String, dynamic>? params]) async {
    try {
      return await client!
          .rpc<T>(name, params: params)
          .timeout(const Duration(seconds: 12));
    } on PostgrestException catch (e) {
      if (e.code == 'P0001') throw WordGameRefused(e.message);
      rethrow;
    }
  }

  Future<List<WordGame>?> list() async {
    if (client == null) return null;
    try {
      final rows = await _call<List<dynamic>>('word_game_list');
      return [
        for (final row in rows)
          WordGame.fromJson(Map<String, dynamic>.from(row as Map)),
      ];
    } on PostgrestException catch (e) {
      // L’app peut être installée avant la mise à jour du serveur.
      if (e.code == 'PGRST202') return null;
      rethrow;
    }
  }

  Future<WordGame> _game(String name, Map<String, dynamic> params) async =>
      WordGame.fromJson(
        Map<String, dynamic>.from(await _call<dynamic>(name, params) as Map),
      );

  Future<WordGame> get(String id) => _game('word_game_get', {'p_id': id});

  /// Le même [id] peut être renvoyé après une coupure, sans créer de doublon.
  Future<WordGame> create(String id, String word, String hint) =>
      _game('word_game_create', {'p_id': id, 'p_word': word, 'p_hint': hint});

  Future<WordGame> guess(String id, String letter) =>
      _game('word_game_guess', {'p_id': id, 'p_letter': letter});

  String _seen(String id) =>
      'word-game.seen.v1.${client?.auth.currentUser?.id}.$id';
  bool seen(String id) => prefs.getBool(_seen(id)) ?? false;
  Future<void> markSeen(String id) => prefs.setBool(_seen(id), true);

  static String newId() {
    final random = Random.secure();
    final b = List.generate(16, (_) => random.nextInt(256));
    b[6] = b[6] & 0x0f | 0x40;
    b[8] = b[8] & 0x3f | 0x80;
    final hex = b.map((v) => v.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }
}
