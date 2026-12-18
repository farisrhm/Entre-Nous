import 'dart:math';

class CinemaMovie {
  final int id;
  final String title, overview, year;
  final String? poster, backdrop;
  final int? runtime, seasons, episodes;
  final List<String> genres;
  final String? addedBy;
  final DateTime? watchedAt;
  const CinemaMovie({
    required this.id,
    required this.title,
    this.overview = '',
    this.year = '',
    this.poster,
    this.backdrop,
    this.runtime,
    this.seasons,
    this.episodes,
    this.genres = const [],
    this.addedBy,
    this.watchedAt,
  });
  bool get isSeries => id < 0;
  String get mediaLabel => isSeries ? "Série" : "Film";
  bool get watched => watchedAt != null;
  String get duration => runtime == null
      ? 'Durée inconnue'
      : '${runtime! ~/ 60}h${(runtime! % 60).toString().padLeft(2, '0')}${isSeries ? ' / épisode' : ''}';
  factory CinemaMovie.fromJson(Map<String, dynamic> row) {
    final j = row['metadata'] is Map
        ? Map<String, dynamic>.from(row['metadata'])
        : row;
    return CinemaMovie(
      id: (row['tmdb_id'] ?? j['id']) as int,
      title: (j['title'] as String?)?.isNotEmpty == true
          ? j['title']
          : 'Une histoire à retrouver',
      overview: j['overview'] ?? '',
      year: j['year'] ?? '',
      poster: j['poster_path'],
      backdrop: j['backdrop_path'],
      runtime: j['runtime'],
      seasons: j['seasons'],
      episodes: j['episodes'],
      genres: (j['genres'] as List? ?? []).cast<String>(),
      addedBy: row['added_by'],
      watchedAt: DateTime.tryParse(row['watched_at'] ?? ''),
    );
  }
  Map<String, dynamic> toJson() => {
    'tmdb_id': id,
    'added_by': addedBy,
    'watched_at': watchedAt?.toIso8601String(),
    'metadata': {
      'id': id,
      'title': title,
      'overview': overview,
      'year': year,
      'poster_path': poster,
      'backdrop_path': backdrop,
      'runtime': runtime,
      'media_type': isSeries ? 'tv' : 'movie',
      'seasons': seasons,
      'episodes': episodes,
      'genres': genres,
    },
  };
}

class CinemaReview {
  final int movie, rating;
  final String user, comment;
  const CinemaReview(this.movie, this.user, this.rating, this.comment);
  factory CinemaReview.fromJson(Map<String, dynamic> j) =>
      CinemaReview(j['tmdb_id'], j['user_id'], j['rating'], j['comment'] ?? '');
  Map<String, dynamic> toJson() => {
    'tmdb_id': movie,
    'user_id': user,
    'rating': rating,
    'comment': comment,
  };
}

class CinemaRound {
  final String id, status;
  final List<int> movies;
  final int? selected;
  const CinemaRound(this.id, this.status, this.movies, this.selected);
  factory CinemaRound.fromJson(Map<String, dynamic> j) => CinemaRound(
    j['id'],
    j['status'],
    (j['movie_ids'] as List).cast<int>(),
    j['selected_id'],
  );
}

class CinemaVote {
  final int movie;
  final String user;
  final bool liked;
  const CinemaVote(this.movie, this.user, this.liked);
  factory CinemaVote.fromJson(Map<String, dynamic> j) =>
      CinemaVote(j['tmdb_id'], j['user_id'], j['liked']);
}

class CinemaCollection {
  final List<CinemaMovie> movies;
  final List<CinemaReview> reviews;
  final CinemaRound? round;
  final bool offline;
  const CinemaCollection({
    this.movies = const [],
    this.reviews = const [],
    this.round,
    this.offline = false,
  });
}

enum CinemaStatus { toWatch, watched, all }

class CinemaFilter {
  final String query;
  final String? genre;
  final bool? series;
  final int? maxMinutes;
  final CinemaStatus status;
  const CinemaFilter({
    this.query = '',
    this.genre,
    this.series,
    this.maxMinutes,
    this.status = CinemaStatus.toWatch,
  });
  List<CinemaMovie> apply(List<CinemaMovie> movies) => movies
      .where(
        (m) =>
            (status == CinemaStatus.all ||
                (status == CinemaStatus.watched) == m.watched) &&
            (genre == null || m.genres.contains(genre)) &&
            (series == null || m.isSeries == series) &&
            (maxMinutes == null ||
                (m.runtime != null && m.runtime! <= maxMinutes!)) &&
            _normalize(m.title).contains(_normalize(query.trim())),
      )
      .toList();
  static String _normalize(String s) {
    var result = s.toLowerCase();
    const accents = {
      'é': 'e',
      'è': 'e',
      'ê': 'e',
      'ë': 'e',
      'à': 'a',
      'â': 'a',
      'ä': 'a',
      'î': 'i',
      'ï': 'i',
      'ô': 'o',
      'ö': 'o',
      'ù': 'u',
      'û': 'u',
      'ü': 'u',
      'ç': 'c',
      'œ': 'oe',
    };
    accents.forEach((a, b) => result = result.replaceAll(a, b));
    return result;
  }
}

CinemaMovie surpriseMovie(List<CinemaMovie> candidates, Random random) {
  final unseen = candidates.where((m) => !m.watched).toList();
  if (unseen.isEmpty) {
    throw StateError('Aucun titre à voir dans cette sélection.');
  }
  return unseen[random.nextInt(unseen.length)];
}
