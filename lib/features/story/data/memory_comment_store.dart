import 'dart:convert';
import 'dart:math';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/application/providers.dart';
import '../../../core/data/supabase_wedding_repository.dart';
import '../domain/memory_comment.dart';

final memoryCommentStoreProvider = Provider<MemoryCommentStore>((ref) {
  ref.watch(authRevisionProvider);
  final repo = ref.watch(repositoryProvider);
  return MemoryCommentStore(
    ref.watch(preferencesProvider),
    repo is SupabaseWeddingRepository ? repo.client : null,
  );
});
String newCommentId() {
  final random = Random.secure(), bytes = List<int>.filled(16, 0);
  for (var i = 0; i < 16; i++) {
    bytes[i] = random.nextInt(256);
  }
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  final s = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${s.substring(0, 8)}-${s.substring(8, 12)}-${s.substring(12, 16)}-${s.substring(16, 20)}-${s.substring(20)}';
}

class MemoryCommentStore {
  final SharedPreferences prefs;
  final SupabaseClient? client;
  MemoryCommentStore(this.prefs, this.client);
  String get userId => client?.auth.currentUser?.id ?? 'local';
  static const localKey = 'memory-comments.v1';
  List<MemoryComment> _local() =>
      (jsonDecode(prefs.getString(localKey) ?? '[]') as List)
          .map((j) => MemoryComment.fromJson(Map<String, dynamic>.from(j)))
          .toList();
  Future<List<MemoryComment>> list(String memoryId, int page) async {
    if (client != null) {
      final rows = await client!
          .from('memory_comments')
          .select()
          .eq('entry_key', 'memory:$memoryId')
          .order('created_at', ascending: false)
          .order('id')
          .range(page * 20, page * 20 + 19)
          .timeout(const Duration(seconds: 12));
      return rows.map(MemoryComment.fromJson).toList().reversed.toList();
    }
    final rows = _local().where((c) => c.memoryId == memoryId).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return rows.skip(page * 20).take(20).toList().reversed.toList();
  }

  Future<void> save(
    String id,
    String memoryId,
    String text, {
    int version = 0,
  }) async {
    final body = text.trim();
    if (body.isEmpty || body.runes.length > 2000) {
      throw const FormatException(
        'Écris un commentaire de 1 à 2000 caractères.',
      );
    }
    if (client != null) {
      await client!
          .rpc(
            'save_memory_comment',
            params: {
              'p_id': id,
              'p_memory_id': memoryId,
              'p_body': body,
              'p_version': version,
            },
          )
          .timeout(const Duration(seconds: 12));
      return;
    }
    final rows = _local();
    final index = rows.indexWhere((c) => c.id == id);
    final old = index < 0 ? null : rows[index];
    if (old != null && (old.authorId != userId || old.memoryId != memoryId)) {
      throw StateError('Commentaire privé');
    }
    if (old?.body == body) return;
    if ((old == null && version != 0) ||
        (old != null && old.version != version)) {
      throw StateError('Actualise le commentaire avant de le modifier.');
    }
    final value = MemoryComment(
      id: id,
      memoryId: memoryId,
      authorId: userId,
      body: body,
      version: (old?.version ?? 0) + 1,
      createdAt: old?.createdAt ?? DateTime.now().toUtc(),
    );
    index < 0 ? rows.add(value) : rows[index] = value;
    await _write(rows);
  }

  Future<void> delete(MemoryComment comment) async {
    if (client != null) {
      await client!
          .rpc(
            'delete_memory_comment',
            params: {
              'p_id': comment.id,
              'p_memory_id': comment.memoryId,
              'p_version': comment.version,
            },
          )
          .timeout(const Duration(seconds: 12));
      return;
    }
    final rows = _local();
    final current = rows.where((c) => c.id == comment.id).firstOrNull;
    if (current == null) return;
    if (current.authorId != userId || current.version != comment.version) {
      throw StateError('Actualise le commentaire avant de le supprimer.');
    }
    await _write(rows.where((c) => c.id != comment.id).toList());
  }

  Future<void> _write(List<MemoryComment> rows) async {
    if (!await prefs.setString(
      localKey,
      jsonEncode(rows.map((c) => c.toJson()).toList()),
    )) {
      throw StateError('Enregistrement impossible');
    }
  }
}
