import 'dart:convert';
import 'dart:math';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/application/providers.dart';
import '../../../core/data/supabase_wedding_repository.dart';
import '../domain/cinema.dart';

final cinemaStoreProvider = Provider<CinemaStore>((ref) {
  ref.watch(authRevisionProvider);
  final repo = ref.watch(repositoryProvider);
  return CinemaStore(
    ref.watch(preferencesProvider),
    repo is SupabaseWeddingRepository ? repo.client : null,
  );
});
final cinemaProvider =
    AsyncNotifierProvider<CinemaController, CinemaCollection>(
      CinemaController.new,
    );

class CinemaController extends AsyncNotifier<CinemaCollection> {
  bool _loading = false;
  @override
  Future<CinemaCollection> build() => ref.watch(cinemaStoreProvider).load();
  Future<void> refresh() async {
    if (_loading) return;
    _loading = true;
    try {
      final value = await ref.read(cinemaStoreProvider).load();
      if (ref.mounted) state = AsyncData(value);
    } catch (e, s) {
      if (ref.mounted && state.value == null) state = AsyncError(e, s);
    } finally {
      _loading = false;
    }
  }
}

String cinemaRoundId() {
  final r = Random.secure();
  final b = List.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 15) | 64;
  b[8] = (b[8] & 63) | 128;
  final s = b.map((v) => v.toRadixString(16).padLeft(2, '0')).join();
  return '${s.substring(0, 8)}-${s.substring(8, 12)}-${s.substring(12, 16)}-${s.substring(16, 20)}-${s.substring(20)}';
}

class CinemaSearchResult {
  final List<CinemaMovie> movies;
  final bool hasMore;
  const CinemaSearchResult(this.movies, this.hasMore);
}

class CinemaStore {
  final SharedPreferences prefs;
  final SupabaseClient? client;
  CinemaStore(this.prefs, this.client);
  String get userId => client?.auth.currentUser?.id ?? 'local';
  SupabaseClient get _client {
    if (client?.auth.currentSession == null) {
      throw StateError(
        'Connecte-toi à votre espace pour retrouver votre cinéma.',
      );
    }
    return client!;
  }

  String get _cache => 'cinema.collection.v1.$userId';
  Future<List<Map<String, dynamic>>> _all(String table) async {
    final rows = <Map<String, dynamic>>[];
    for (var offset = 0; ; offset += 500) {
      final page = await _client
          .from(table)
          .select()
          .order('tmdb_id')
          .range(offset, offset + 499)
          .timeout(const Duration(seconds: 15));
      rows.addAll(page);
      if (page.length < 500) return rows;
    }
  }

  Future<CinemaCollection> load() async {
    if (client == null) return const CinemaCollection();
    try {
      final result = await Future.wait([
        _all('cinema_movies'),
        _all('cinema_reviews'),
        _client
            .from('cinema_rounds')
            .select()
            .order('created_at', ascending: false)
            .limit(1)
            .timeout(const Duration(seconds: 15)),
      ]);
      final movies = result[0].reversed.map(CinemaMovie.fromJson).toList();
      final reviews = result[1].map(CinemaReview.fromJson).toList();
      await prefs.setString(
        _cache,
        jsonEncode({
          'at': DateTime.now().toUtc().toIso8601String(),
          'movies': movies.map((m) => m.toJson()).toList(),
          'reviews': reviews.map((r) => r.toJson()).toList(),
        }),
      );
      return CinemaCollection(
        movies: movies,
        reviews: reviews,
        round: result[2].isEmpty ? null : CinemaRound.fromJson(result[2].first),
      );
    } catch (_) {
      final raw = prefs.getString(_cache);
      if (raw == null) rethrow;
      final cache = jsonDecode(raw) as Map<String, dynamic>;
      if (DateTime.now().difference(DateTime.parse(cache['at'])) >
          const Duration(days: 30)) {
        await prefs.remove(_cache);
        rethrow;
      }
      return CinemaCollection(
        movies: (cache['movies'] as List)
            .map((j) => CinemaMovie.fromJson(j))
            .toList(),
        reviews: (cache['reviews'] as List)
            .map((j) => CinemaReview.fromJson(j))
            .toList(),
        offline: true,
      );
    }
  }

  Future<Map<String, dynamic>> _call(Map<String, dynamic> body) async {
    try {
      final response = await _client.functions
          .invoke('wedding-cinema', body: body)
          .timeout(const Duration(seconds: 20));
      final data = Map<String, dynamic>.from(response.data as Map);
      if (data['error'] != null) throw StateError(data['error']);
      return data;
    } on FunctionException catch (e) {
      throw StateError(
        e.details is Map
            ? (e.details as Map)['error']?.toString() ??
                  'Catalogue indisponible.'
            : 'Catalogue indisponible.',
      );
    }
  }

  Future<CinemaSearchResult> search(
    String query,
    int page, {
    bool series = false,
  }) async {
    final data = await _call({
      'action': 'search',
      'query': query,
      'media_type': series ? 'tv' : 'movie',
      'page': page,
    });
    return CinemaSearchResult(
      (data['results'] as List).map((m) => CinemaMovie.fromJson(m)).toList(),
      data['hasMore'] == true,
    );
  }

  Future<CinemaMovie> details(int id) async => CinemaMovie.fromJson(
    Map<String, dynamic>.from(
      (await _call({'action': 'details', 'id': id}))['movie'],
    ),
  );
  Future<void> add(int id) async {
    await _call({'action': 'add', 'id': id});
  }

  Future<void> refreshMetadata() async {
    if (client != null) await _call({'action': 'refresh'});
  }

  Future<void> watch(int id, bool value) async {
    await _client
        .rpc('cinema_watch', params: {'p_movie': id, 'p_watched': value})
        .timeout(const Duration(seconds: 15));
  }

  Future<void> review(int id, int rating, String comment) async {
    await _client
        .rpc(
          'cinema_review',
          params: {'p_movie': id, 'p_rating': rating, 'p_comment': comment},
        )
        .timeout(const Duration(seconds: 15));
  }

  Future<String> startRound(String id, List<int> movies) async =>
      (await _client
              .rpc(
                'cinema_start_round',
                params: {'p_id': id, 'p_movies': movies},
              )
              .timeout(const Duration(seconds: 15)))
          as String;
  Future<(CinemaRound, List<CinemaVote>)> round(String id) async {
    final result = await Future.wait([
      _client
          .from('cinema_rounds')
          .select()
          .eq('id', id)
          .single()
          .timeout(const Duration(seconds: 12)),
      _client
          .from('cinema_votes')
          .select()
          .eq('round_id', id)
          .limit(1000)
          .timeout(const Duration(seconds: 12)),
    ]);
    return (
      CinemaRound.fromJson(result[0] as Map<String, dynamic>),
      (result[1] as List).map((v) => CinemaVote.fromJson(v)).toList(),
    );
  }

  Future<void> vote(String round, int movie, bool liked) async {
    await _client
        .rpc(
          'cinema_vote',
          params: {'p_round': round, 'p_movie': movie, 'p_liked': liked},
        )
        .timeout(const Duration(seconds: 15));
  }

  Future<void> closeRound(String id) async {
    await _client
        .rpc('cinema_close_round', params: {'p_round': id})
        .timeout(const Duration(seconds: 15));
  }
}
