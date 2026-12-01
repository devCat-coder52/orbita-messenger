import '../utils/json_utils.dart';
import 'member.dart';

/// Реакция на сообщение в том виде, в каком её отдаёт сервер.
///
/// «Моя» реакция на сервере не приходит: один и тот же payload уходит всем
/// участникам чата, а принадлежность вычисляется по [users].
class MessageReaction {
  final String emoji;
  final int count;
  final List<Member> users;

  const MessageReaction({
    required this.emoji,
    required this.count,
    required this.users,
  });

  bool isMine(int? myId) =>
      myId != null && users.any((user) => user.id == myId);

  factory MessageReaction.fromJson(Map<String, dynamic> json) {
    final rawUsers = json['users'];
    final users = rawUsers is List
        ? rawUsers
              .whereType<Map>()
              .map((user) => Member.fromMap(Map<String, dynamic>.from(user)))
              .toList()
        : <Member>[];

    return MessageReaction(
      emoji: (json['emoji'] ?? '').toString(),
      count: asIntOr(json['count'], users.length),
      users: users,
    );
  }

  Map<String, dynamic> toJson() => {
    'emoji': emoji,
    'count': count,
    'users': users.map((user) => user.toMap()).toList(),
  };
}
