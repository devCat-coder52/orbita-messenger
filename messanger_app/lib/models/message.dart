import 'member.dart';
import 'message_attachment.dart';
import 'message_reaction.dart';

enum MessageStatus {
  sending('sending'),
  sent('sent'),
  read('read'),
  error('error'),
  forwarding('forwarding');

  const MessageStatus(this.wire);
  final String wire;

  static MessageStatus parse(Object? value) {
    return MessageStatus.values.firstWhere(
      (s) => s.wire == value,
      orElse: () => MessageStatus.sent,
    );
  }
}

enum MessageType { text, image, file, voice }

class Message {
  final int? id;
  final Member sender;
  final String content;
  final int timeCreate;
  final MessageStatus status;
  final bool isEdited;
  final bool isEncrypted;

  /// Системное сообщение (плашка по центру): не шифруется и не редактируется.
  final bool isSystem;

  final Map<String, dynamic>? reply;
  final Map<String, dynamic>? forward;

  final String? imageUrl;
  final String? fileUrl;
  final String? fileName;
  final int? fileSize;
  final String? voiceUrl;
  final int? voiceDurationSeconds;

  /// Реакции на сообщение. Пустой список — реакций нет.
  final List<MessageReaction> reactions;

  /// Фотографии альбома. У обычного сообщения пусто.
  final List<MessageAttachment> attachments;

  /// Прогресс отправки альбома, 0..1. Живёт только пока сообщение временное.
  double? uploadProgress;

  bool isSelected;
  bool isTemp;

  Message({
    this.id,
    required this.sender,
    this.content = '',
    required this.timeCreate,
    this.status = MessageStatus.sent,
    this.isEdited = false,
    this.isEncrypted = false,
    this.isSystem = false,
    this.reply,
    this.forward,
    this.imageUrl,
    this.fileUrl,
    this.fileName,
    this.fileSize,
    this.voiceUrl,
    this.voiceDurationSeconds,
    this.reactions = const [],
    this.attachments = const [],
    this.uploadProgress,
    this.isSelected = false,
    this.isTemp = false,
  });

  MessageType get type {
    if (hasImage) return MessageType.image;
    if (hasFile) return MessageType.file;
    if (hasVoice) return MessageType.voice;
    return MessageType.text;
  }

  bool get hasImage => imageUrl != null && imageUrl!.isNotEmpty;

  /// Альбом: больше одной фотографии в одном сообщении.
  bool get hasAlbum => attachments.length > 1;

  List<String> get albumUrls =>
      attachments.map((attachment) => attachment.url).toList();
  bool get hasFile => fileUrl != null && fileUrl!.isNotEmpty;
  bool get hasVoice => voiceUrl != null && voiceUrl!.isNotEmpty;
  bool get isForwarding => status == MessageStatus.forwarding;

  DateTime get createdAt => DateTime.fromMillisecondsSinceEpoch(timeCreate);

  factory Message.fromJson(Map<String, dynamic> json) {
    final rawSender = json['sender'];
    final sender = rawSender is Map
        ? Member.fromMap(Map<String, dynamic>.from(rawSender))
        : Member.anonymous();

    return Message(
      id: _asInt(json['id']),
      sender: sender,
      content: (json['content'] ?? '').toString(),
      timeCreate: _asInt(json['time_create']) ?? 0,
      status: MessageStatus.parse(json['status']),
      isEdited: json['is_edited'] == true,
      isEncrypted: json['is_encrypted'] == true,
      isSystem: json['is_system'] == true,
      reply: _asMap(json['reply']),
      forward: _asMap(json['forward']),
      imageUrl: json['image_url']?.toString(),
      fileUrl: json['file_url']?.toString(),
      fileName: json['file_name']?.toString(),
      fileSize: _asInt(json['file_size']),
      voiceUrl: json['voice_url']?.toString(),
      voiceDurationSeconds: _asInt(json['voice_duration']),
      reactions: _asReactions(json['reactions']),
      attachments: _asAttachments(json['attachments']),
      isSelected: json['is_selected'] == true,
      isTemp: json['is_temp'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'sender': sender.toMap(),
    'content': content,
    'time_create': timeCreate.toString(),
    'status': status.wire,
    'is_edited': isEdited,
    'is_encrypted': isEncrypted,
    'is_system': isSystem,
    'reply': reply,
    'forward': forward,
    'image_url': imageUrl,
    'file_url': fileUrl,
    'file_name': fileName,
    'file_size': fileSize,
    'voice_url': voiceUrl,
    'voice_duration': voiceDurationSeconds?.toString(),
    'reactions': reactions.map((reaction) => reaction.toJson()).toList(),
    'attachments': attachments.map((att) => att.toJson()).toList(),
    'is_selected': isSelected,
    'is_temp': isTemp,
  };

  Message copyWith({
    int? id,
    Member? sender,
    String? content,
    int? timeCreate,
    MessageStatus? status,
    bool? isEdited,
    bool? isEncrypted,
    bool? isSystem,
    Map<String, dynamic>? reply,
    Map<String, dynamic>? forward,
    String? imageUrl,
    String? fileUrl,
    String? fileName,
    int? fileSize,
    String? voiceUrl,
    int? voiceDurationSeconds,
    List<MessageReaction>? reactions,
    List<MessageAttachment>? attachments,
    bool? isSelected,
    bool? isTemp,
  }) {
    return Message(
      id: id ?? this.id,
      sender: sender ?? this.sender,
      content: content ?? this.content,
      timeCreate: timeCreate ?? this.timeCreate,
      status: status ?? this.status,
      isEdited: isEdited ?? this.isEdited,
      isEncrypted: isEncrypted ?? this.isEncrypted,
      isSystem: isSystem ?? this.isSystem,
      reply: reply ?? this.reply,
      forward: forward ?? this.forward,
      imageUrl: imageUrl ?? this.imageUrl,
      fileUrl: fileUrl ?? this.fileUrl,
      fileName: fileName ?? this.fileName,
      fileSize: fileSize ?? this.fileSize,
      voiceUrl: voiceUrl ?? this.voiceUrl,
      voiceDurationSeconds: voiceDurationSeconds ?? this.voiceDurationSeconds,
      reactions: reactions ?? this.reactions,
      attachments: attachments ?? this.attachments,
      isSelected: isSelected ?? this.isSelected,
      isTemp: isTemp ?? this.isTemp,
    );
  }

  static int? _asInt(Object? value) {
    if (value is int) return value;
    if (value is String) return int.tryParse(value);
    return null;
  }

  static Map<String, dynamic>? _asMap(Object? value) {
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  }

  static List<MessageAttachment> _asAttachments(Object? value) {
    if (value is! List) return const [];
    final attachments = value
        .whereType<Map>()
        .map((item) => MessageAttachment.fromJson(Map<String, dynamic>.from(item)))
        .where((attachment) => attachment.url.isNotEmpty)
        .toList();
    attachments.sort((a, b) => a.position.compareTo(b.position));
    return attachments;
  }

  static List<MessageReaction> _asReactions(Object? value) {
    if (value is! List) return const [];
    return value
        .whereType<Map>()
        .map((item) => MessageReaction.fromJson(Map<String, dynamic>.from(item)))
        .where((reaction) => reaction.emoji.isNotEmpty)
        .toList();
  }

  static Map<String, dynamic>? buildReplyPayload(Message? replied) {
    if (replied == null) return null;
    // Формат совпадает с серверным reply: иначе Message.fromJson
    // не находит автора и показывает UNKNOWN.
    final payload = <String, dynamic>{
      'id': replied.id,
      'time_create': replied.timeCreate,
      'sender': replied.sender.toMap(),
      'content': replied.content,
      'image_url': replied.imageUrl,
      'file_url': replied.fileUrl,
      'file_name': replied.fileName,
      'voice_url': replied.voiceUrl,
      'voice_duration': replied.voiceDurationSeconds,
    };
    payload.removeWhere((_, v) => v == null);
    return payload;
  }
}
