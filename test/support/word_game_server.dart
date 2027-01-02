import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:jusqua_nous/features/word_game/domain/word_game.dart';

const me = 'b52d499a-f6a9-4772-ad91-149d853e36e5';
const partner = '86828ab6-34fb-4956-b54c-607d945cb445';

class ServerGame {
  final String id, word;
  final String? hint;
  final bool mine;
  String letters;
  ServerGame(this.id, this.word, this.hint, this.mine, this.letters);

  List<String> get _cells => spellWord(word).split('');
  int get mistakes =>
      letters.split('').where((l) => !foldWord(word).contains(l)).length;
  String get status =>
      _cells.every((c) => !isLetter(c) || letters.contains(foldWord(c)))
      ? 'won'
      : mistakes >= 7
      ? 'lost'
      : 'playing';
  Map<String, dynamic> view() {
    final open = mine || status != 'playing';
    return {
      'id': id,
      'mine': mine,
      'author': mine ? 'Faris' : 'Alyssa',
      'guesser': mine ? 'Alyssa' : 'Faris',
      'hint': hint,
      'word': open ? word : null,
      'status': status,
      'letters': letters,
      'mistakes': mistakes,
      'created_at': '2027-01-02T12:00:00Z',
      'cells': [
        for (final c in _cells)
          open || !isLetter(c) || letters.contains(foldWord(c)) ? c : null,
      ],
    };
  }
}

/// Serveur en mémoire : seul HTTP est remplacé. Les vraies règles SQL sont
/// vérifiées dans backend/supabase/tests/word_game.mjs.
class WordGameServer {
  final games = <ServerGame>[];
  final guesses = <String>[];
  bool offline = false, missing = false, loseReply = false;

  ServerGame game(
    String word, {
    required bool mine,
    String? hint,
    String letters = '',
  }) {
    final game = ServerGame(
      '00000000-0000-4000-8000-${'${games.length}'.padLeft(12, '0')}',
      word,
      hint,
      mine,
      letters,
    );
    games.add(game);
    return game;
  }

  Future<http.Response> handle(http.Request request) async {
    final (body, status) = _respond(request);
    return http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
      request: request,
    );
  }

  (Object?, int) _respond(http.Request request) {
    final path = request.url.path;
    if (path == '/auth/v1/token') {
      return (
        {
          'access_token': 'token',
          'refresh_token': 'refresh',
          'token_type': 'bearer',
          'expires_in': 360000,
          'user': {
            'id': me,
            'aud': 'authenticated',
            'created_at': '2026-01-01T00:00:00Z',
            'app_metadata': {},
            'user_metadata': {},
          },
        },
        200,
      );
    }
    if (path == '/functions/v1/wedding-list') {
      return (
        {
          'userId': me,
          'members': [
            {'id': me, 'name': 'Faris'},
            {'id': partner, 'name': 'Alyssa'},
          ],
          'entries': [],
        },
        200,
      );
    }
    if (offline) return ({'message': 'down'}, 500);
    if (missing) return ({'code': 'PGRST202', 'message': 'missing'}, 404);
    final body =
        jsonDecode(request.body.isEmpty ? '{}' : request.body)
            as Map<String, dynamic>? ??
        const {};
    ServerGame? find() => games.where((g) => g.id == body['p_id']).firstOrNull;
    switch (path.split('/').last) {
      case 'word_game_list':
        return ([for (final g in games) g.view()], 200);
      case 'word_game_get':
        return (find()!.view(), 200);
      case 'word_game_guess':
        final letter = body['p_letter'] as String;
        guesses.add(letter);
        if (!find()!.letters.contains(letter)) find()!.letters += letter;
        return (find()!.view(), 200);
      case 'word_game_create':
        if (find() == null) {
          games.add(
            ServerGame(body['p_id'], body['p_word'], body['p_hint'], true, ''),
          );
        }
        if (loseReply) {
          loseReply = false;
          return ({'message': 'down'}, 500);
        }
        return (find()!.view(), 200);
    }
    return ({}, 404);
  }
}
