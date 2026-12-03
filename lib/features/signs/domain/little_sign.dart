import 'dart:math';
import 'dart:ui';

class SignPoint {
  final double x, y;
  final int ms;
  const SignPoint(this.x, this.y, this.ms);
  Offset get offset => Offset(x, y);
  List<num> toJson() => [x, y, ms];
}

class SignGesture {
  final List<List<SignPoint>> strokes;
  const SignGesture(this.strokes);
  static const empty = SignGesture([]);
  int get duration =>
      strokes.where((s) => s.isNotEmpty).lastOrNull?.last.ms ?? 0;
  int get pointCount => strokes.fold(0, (n, s) => n + s.length);
  bool get isEmpty => strokes.isEmpty;
  Map<String, dynamic> toJson() => {
    'version': 1,
    'strokes': [
      for (final s in strokes) [for (final p in s) p.toJson()],
    ],
  };
  factory SignGesture.fromJson(Map<String, dynamic> json) {
    final gesture = SignGesture([
      for (final s in json['strokes'] as List)
        [
          for (final p in s as List)
            SignPoint(
              (p[0] as num).toDouble(),
              (p[1] as num).toDouble(),
              (p[2] as num).toInt(),
            ),
        ],
    ]);
    var previous = -1;
    if (json['version'] != 1 ||
        gesture.strokes.length > 80 ||
        gesture.pointCount > 6000) {
      throw const FormatException('Tracé invalide');
    }
    for (final stroke in gesture.strokes) {
      if (stroke.isEmpty) throw const FormatException('Trait vide');
      for (final p in stroke) {
        if (!p.x.isFinite ||
            !p.y.isFinite ||
            p.x < 0 ||
            p.x > 1 ||
            p.y < 0 ||
            p.y > 1 ||
            p.ms < previous ||
            p.ms < 0 ||
            p.ms > 120000) {
          throw const FormatException('Point invalide');
        }
        previous = p.ms;
      }
    }
    if (!gesture.isEmpty && gesture.strokes.first.first.ms != 0) {
      throw const FormatException('Début invalide');
    }
    return gesture;
  }

  /// Interpolates only the segment under the playhead. Never bridges pen lifts.
  List<List<Offset>> visibleAt(int ms) => [
    for (final stroke in strokes)
      if (stroke.first.ms <= ms) _partial(stroke, ms),
  ];
  static List<Offset> _partial(List<SignPoint> stroke, int ms) {
    final result = <Offset>[];
    for (var i = 0; i < stroke.length; i++) {
      final p = stroke[i];
      if (p.ms <= ms) {
        result.add(p.offset);
        continue;
      }
      if (i > 0) {
        final a = stroke[i - 1];
        result.add(
          Offset.lerp(a.offset, p.offset, (ms - a.ms) / (p.ms - a.ms))!,
        );
      }
      break;
    }
    return result;
  }
}

/// Time is supplied by a monotonic clock, not frame count or wall-clock time.
class SignRecorder {
  final List<List<SignPoint>> _strokes;
  int? _origin;
  int _resume;
  bool drawing = false;
  SignRecorder([SignGesture seed = SignGesture.empty])
    : _strokes = [for (final s in seed.strokes) List.of(s)],
      _resume = seed.duration;
  SignGesture get gesture =>
      SignGesture([for (final s in _strokes) List.unmodifiable(s)]);
  bool get full => gesture.pointCount >= 6000 || gesture.duration >= 120000;
  bool begin(Offset normalized, int elapsed) {
    if (drawing || full || _strokes.length >= 80) return false;
    _origin ??= elapsed;
    drawing = true;
    _strokes.add([]);
    add(normalized, elapsed);
    return true;
  }

  void add(Offset p, int elapsed) {
    if (!drawing || full) return;
    final t = min(120000, max(0, elapsed - _origin! + _resume));
    _strokes.last.add(
      SignPoint(
        (p.dx.clamp(0, 1) * 100000).round() / 100000,
        (p.dy.clamp(0, 1) * 100000).round() / 100000,
        t,
      ),
    );
  }

  void end() => drawing = false;
  void cancel() {
    if (drawing) _strokes.removeLast();
    drawing = false;
    if (_strokes.isEmpty) {
      _origin = null;
      _resume = 0;
    }
  }

  void undo() {
    drawing = false;
    if (_strokes.isNotEmpty) _strokes.removeLast();
    _origin = null;
    _resume = gesture.duration;
  }
}

class LittleSign {
  final String id, sender, recipient;
  final SignGesture gesture;
  final SignGesture? reply;
  final DateTime created;
  const LittleSign({
    required this.id,
    required this.sender,
    required this.recipient,
    required this.gesture,
    this.reply,
    required this.created,
  });
  factory LittleSign.fromJson(Map<String, dynamic> j) => LittleSign(
    id: j['id'],
    sender: j['sender_id'],
    recipient: j['recipient_id'],
    gesture: SignGesture.fromJson(Map<String, dynamic>.from(j['gesture'])),
    reply: j['reply'] == null
        ? null
        : SignGesture.fromJson(Map<String, dynamic>.from(j['reply'])),
    created: DateTime.parse(j['created_at']),
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'sender_id': sender,
    'recipient_id': recipient,
    'gesture': gesture.toJson(),
    'reply': reply?.toJson(),
    'created_at': created.toIso8601String(),
  };
  int get duration =>
      gesture.duration + (reply == null ? 0 : 650 + reply!.duration);
}
