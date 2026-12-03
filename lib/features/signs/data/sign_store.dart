import 'dart:convert';
import 'dart:math';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/application/providers.dart';
import '../../../core/data/supabase_wedding_repository.dart';
import '../domain/little_sign.dart';

final signStoreProvider = Provider<SignStore>((ref) {
  ref.watch(authRevisionProvider);
  final repo = ref.watch(repositoryProvider);
  return SignStore(
    ref.watch(preferencesProvider),
    repo is SupabaseWeddingRepository ? repo.client : null,
  );
});
String newSignId() {
  final r = Random.secure();
  final b = List.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 15) | 64;
  b[8] = (b[8] & 63) | 128;
  final h = b.map((v) => v.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

class SignStore {
  final SharedPreferences prefs;
  final SupabaseClient? client;
  SignStore(this.prefs, this.client);
  String get userId => client?.auth.currentUser?.id ?? 'local';
  bool get local => client == null;
  String get _localKey => 'little-signs.local.v1';
  Future<List<LittleSign>> list(int page, {bool favorites = false}) async {
    if (client == null) {
      var all = (jsonDecode(prefs.getString(_localKey) ?? '[]') as List)
          .map((j) => LittleSign.fromJson(j))
          .toList()
          .reversed;
      if (favorites) {
        final ids = await favoriteIds();
        all = all.where((s) => ids.contains(s.id));
      }
      return all.skip(page * 12).take(12).toList();
    }
    var query = client!.from('little_signs').select();
    if (favorites) {
      final ids = await favoriteIds();
      if (ids.isEmpty) return [];
      query = query.inFilter('id', ids.toList());
    }
    final rows = await query
        .order('created_at', ascending: false)
        .order('id')
        .range(page * 12, page * 12 + 11)
        .timeout(const Duration(seconds: 15));
    return rows.map(LittleSign.fromJson).toList();
  }

  Future<LittleSign> get(String id) async {
    if (client == null) {
      return (jsonDecode(prefs.getString(_localKey) ?? '[]') as List)
          .map((j) => LittleSign.fromJson(j))
          .firstWhere((s) => s.id == id);
    }
    return LittleSign.fromJson(
      await client!
          .from('little_signs')
          .select()
          .eq('id', id)
          .single()
          .timeout(const Duration(seconds: 15)),
    );
  }

  Future<void> send(
    String id,
    SignGesture gesture, {
    bool reply = false,
  }) async {
    if (gesture.isEmpty) {
      throw const FormatException('Dessine un petit signe avant de l’envoyer.');
    }
    SignGesture.fromJson(gesture.toJson());
    if (client != null) {
      await client!
          .rpc(
            'send_little_sign',
            params: {
              'p_id': id,
              'p_gesture': gesture.toJson(),
              'p_reply': reply,
            },
          )
          .timeout(const Duration(seconds: 15));
    } else {
      final rows = (jsonDecode(prefs.getString(_localKey) ?? '[]') as List)
          .cast<Map<String, dynamic>>();
      final old = rows.where((j) => j['id'] == id).firstOrNull;
      if (reply) {
        throw StateError('La réponse à deux nécessite votre espace Supabase.');
      }
      if (old == null) {
        rows.add(
          LittleSign(
            id: id,
            sender: userId,
            recipient: 'partner',
            gesture: gesture,
            created: DateTime.now().toUtc(),
          ).toJson(),
        );
      }
      if (!await prefs.setString(_localKey, jsonEncode(rows))) {
        throw StateError('Enregistrement impossible');
      }
    }
  }

  Future<Set<String>> favoriteIds() async {
    if (client == null) {
      return (prefs.getStringList('little-sign-favorites.$userId') ?? [])
          .toSet();
    }
    final rows = await client!
        .from('little_sign_favorites')
        .select('sign_id')
        .eq('user_id', userId)
        .timeout(const Duration(seconds: 15));
    return rows.map((r) => r['sign_id'] as String).toSet();
  }

  Future<void> favorite(String id, bool value) async {
    if (client != null) {
      await client!
          .rpc(
            'favorite_little_sign',
            params: {'p_id': id, 'p_favorite': value},
          )
          .timeout(const Duration(seconds: 15));
    } else {
      final ids = await favoriteIds();
      value ? ids.add(id) : ids.remove(id);
      if (!await prefs.setStringList(
        'little-sign-favorites.$userId',
        ids.toList(),
      )) {
        throw StateError('Enregistrement impossible');
      }
    }
  }

  String draftKey(String? replyTo) =>
      'little-sign-draft.v1.$userId.${replyTo ?? 'new'}';
  Map<String, dynamic>? draft(String? replyTo) {
    try {
      final raw = prefs.getString(draftKey(replyTo));
      return raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveDraft(
    String? replyTo,
    String id,
    SignGesture gesture, {
    bool pending = false,
  }) async {
    if (!await prefs.setString(
      draftKey(replyTo),
      jsonEncode({'id': id, 'gesture': gesture.toJson(), 'pending': pending}),
    )) {
      throw StateError('Brouillon non sauvegardé');
    }
  }

  Future<void> clearDraft(String? replyTo) async {
    await prefs.remove(draftKey(replyTo));
  }
}
