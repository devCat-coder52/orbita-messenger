import '../utils/json_utils.dart';

/// Вложение сообщения: одна фотография альбома.
///
/// Порядок задаётся полем [position] — сервер отдаёт вложения уже
/// отсортированными, но полагаться на это в UI не стоит.
class MessageAttachment {
  final String kind;
  final String url;
  final int? width;
  final int? height;
  final int? size;
  final int position;

  const MessageAttachment({
    this.kind = 'image',
    required this.url,
    this.width,
    this.height,
    this.size,
    this.position = 0,
  });

  factory MessageAttachment.fromJson(Map<String, dynamic> json) {
    return MessageAttachment(
      kind: (json['kind'] ?? 'image').toString(),
      url: (json['url'] ?? '').toString(),
      width: asInt(json['width']),
      height: asInt(json['height']),
      size: asInt(json['size']),
      position: asIntOr(json['position'], 0),
    );
  }

  Map<String, dynamic> toJson() => {
    'kind': kind,
    'url': url,
    'width': width,
    'height': height,
    'size': size,
    'position': position,
  };

  bool get isImage => kind == 'image' && url.isNotEmpty;
}
