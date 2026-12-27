import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/application/providers.dart';
import '../../../core/data/supabase_wedding_repository.dart';
import '../domain/moment.dart';

final momentStoreProvider = Provider<MomentStore>((ref) {
  ref.watch(authRevisionProvider);
  final repo = ref.watch(repositoryProvider);
  return MomentStore(repo is SupabaseWeddingRepository ? repo : null);
});

/// Newest first. Null while the shared space has no daily moments yet.
final momentsProvider = FutureProvider.autoDispose<List<Moment>?>(
  (ref) => ref.watch(momentStoreProvider).list(),
  retry: (_, _) => null,
);

class MomentClosed implements Exception {}

class MomentStore {
  final SupabaseWeddingRepository? repository;
  const MomentStore(this.repository);

  Future<List<Moment>?> list() async {
    final repository = this.repository;
    if (repository == null) return null;
    try {
      final rows = await repository.client
          .rpc<List<dynamic>>('list_moments')
          .timeout(const Duration(seconds: 12));
      return [
        for (final row in rows)
          Moment.fromJson(Map<String, dynamic>.from(row as Map)),
      ];
    } on PostgrestException catch (e) {
      // The app may be installed before the migration is applied.
      if (e.code == 'PGRST202') return null;
      rethrow;
    }
  }

  Future<String> upload(Uint8List bytes, String mime) =>
      repository!.uploadPhoto(bytes, mime).timeout(const Duration(minutes: 2));

  Future<void> send(String day, String photo) async {
    try {
      await repository!.client
          .rpc<void>('send_moment', params: {'p_day': day, 'p_photo': photo})
          .timeout(const Duration(seconds: 12));
    } on PostgrestException catch (e) {
      if (e.message.contains('terminé')) throw MomentClosed();
      rethrow;
    }
  }
}
