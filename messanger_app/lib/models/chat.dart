import '../utils/json_utils.dart';
import '../utils/time_formatter.dart';

enum ChatMessageType { text, image, voice, file, album }

enum ChatMessageStatus { sent, read }

class Chat {
  int? chatId;
  final int userId;
  final String userName;
  final String? avatarUrl;
  bool? isOnline;

  /// Время последнего визита собеседника (null — не показывать или неизвестно).
  DateTime? lastSeen;

  /// Собеседник скрыл время последнего визита.
  bool lastSeenHidden;

  bool isPinned;
  bool isMuted;
  int? messageSender;
  int? messageForwarder;
  int? messageTime;
  String? messageText;
  bool? messageIsEncrypted;
  ChatMessageType messageType;
  int unreadCount;
  ChatMessageStatus messageStatus;

  /// Сколько фотографий в последнем сообщении, если это альбом.
  int messageAttachmentsCount;

  Chat({
    this.chatId,
    required this.userId,
    required this.userName,
    this.avatarUrl,
    this.isOnline,
    this.lastSeen,
    this.lastSeenHidden = false,
    this.isPinned = false,
    this.isMuted = false,
    this.messageSender,
    this.messageForwarder,
    this.messageTime,
    this.messageText,
    this.messageIsEncrypted = false,
    required this.messageType,
    this.unreadCount = 0,
    this.messageStatus = ChatMessageStatus.sent,
    this.messageAttachmentsCount = 0,
  });

  factory Chat.fromJson(Map<String, dynamic> json) {
    return Chat(
      chatId: asInt(json['chat_id']),
      userId: asIntOr(json['user_id'], -1),
      userName: (json['user_name'] ?? 'Чат').toString(),
      avatarUrl: json['avatar_url'] as String?,
      isOnline: json['is_online'] == true,
      lastSeen: json['last_seen'] is String
          ? DateTime.tryParse(json['last_seen'] as String)?.toLocal()
          : null,
      lastSeenHidden: json['last_seen_hidden'] == true,
      isPinned: json['is_pinned'] == true,
      isMuted: json['is_muted'] == true,
      messageSender: asInt(json['message_sender']),
      messageForwarder: asInt(json['message_forwarder']),
      messageTime: asInt(json['message_time']),
      messageText: json['message_text'] as String?,
      messageIsEncrypted: json['message_is_encrypted'] == true,
      messageType: MessageTypeX.parse(json['message_type']),
      unreadCount: asIntOr(json['unread_count'], 0),
      messageAttachmentsCount: asIntOr(json['message_attachments_count'], 0),
      messageStatus: json['message_status'] == 'read'
          ? ChatMessageStatus.read
          : ChatMessageStatus.sent,
    );
  }

  Map<String, dynamic> toJson() => {
    'chat_id': chatId,
    'user_id': userId,
    'user_name': userName,
    'avatar_url': avatarUrl,
    'is_online': isOnline,
    'last_seen': lastSeen?.toUtc().toIso8601String(),
    'last_seen_hidden': lastSeenHidden,
    'is_pinned': isPinned,
    'is_muted': isMuted,
    'message_sender': messageSender,
    'message_forwarder': messageForwarder,
    'message_time': messageTime,
    'message_text': messageText,
    'message_is_encrypted': messageIsEncrypted,
    'message_type': messageType.name,
    'unread_count': unreadCount,
    'message_status': messageStatus.name,
    'message_attachments_count': messageAttachmentsCount,
  };

  static String _photosWord(int count) {
    final mod100 = count % 100;
    final mod10 = count % 10;
    if (mod100 >= 11 && mod100 <= 14) return 'фотографий';
    if (mod10 == 1) return 'фотография';
    if (mod10 >= 2 && mod10 <= 4) return 'фотографии';
    return 'фотографий';
  }

  String get formattedTime {
    if (messageTime == null) return '';
    final dateTime = DateTime.fromMillisecondsSinceEpoch(messageTime!);
    return TimeFormatter.chatListTime(dateTime);
  }

  String get previewText {
    if (messageForwarder != null) return 'Пересланное сообщение';
    return switch (messageType) {
      ChatMessageType.album =>
        messageAttachmentsCount > 0
            ? '$messageAttachmentsCount ${_photosWord(messageAttachmentsCount)}'
            : 'Альбом',
      ChatMessageType.image => 'Фотография',
      ChatMessageType.voice => 'Голосовое сообщение',
      ChatMessageType.file => 'Файл',
      ChatMessageType.text => messageText ?? 'Нет сообщений',
    };
  }

  void togglePin() => isPinned = !isPinned;

  void toggleMute() => isMuted = !isMuted;

  /// Порядок чатов в списке — тот же, что на сервере
  /// (`ORDER BY is_pinned DESC, time_create DESC NULLS LAST`): закреплённые
  /// сверху, дальше по времени последнего сообщения, без сообщений — в конце.
  ///
  /// Компаратор общий для кэша и сети: если кэш сортировать иначе (например,
  /// по времени записи в базу), при каждом обновлении список сначала
  /// показывается в одном порядке, а потом переставляется в другой.
  static int compareForList(Chat a, Chat b) {
    if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;

    final byTime = (b.messageTime ?? 0).compareTo(a.messageTime ?? 0);
    if (byTime != 0) return byTime;

    // При равном времени нужен устойчивый признак, иначе чаты меняются
    // местами при каждой пересортировке.
    return (a.chatId ?? 0).compareTo(b.chatId ?? 0);
  }
}

extension MessageTypeX on ChatMessageType {
  static ChatMessageType parse(Object? value) {
    return switch (value?.toString()) {
      'image' => ChatMessageType.image,
      'voice' => ChatMessageType.voice,
      'file' => ChatMessageType.file,
      'album' => ChatMessageType.album,
      _ => ChatMessageType.text,
    };
  }

  String toJson() => name;
}
