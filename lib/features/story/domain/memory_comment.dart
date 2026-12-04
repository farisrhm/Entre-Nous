class MemoryComment {
  final String id, memoryId, authorId, body;
  final int version;
  final DateTime createdAt;
  const MemoryComment({
    required this.id,
    required this.memoryId,
    required this.authorId,
    required this.body,
    required this.version,
    required this.createdAt,
  });
  factory MemoryComment.fromJson(Map<String, dynamic> j) => MemoryComment(
    id: j['id'],
    memoryId: (j['entry_key'] as String).substring(7),
    authorId: j['author_id'],
    body: j['body'],
    version: j['version'],
    createdAt: DateTime.parse(j['created_at']),
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'entry_key': 'memory:$memoryId',
    'author_id': authorId,
    'body': body,
    'version': version,
    'created_at': createdAt.toUtc().toIso8601String(),
  };
}
