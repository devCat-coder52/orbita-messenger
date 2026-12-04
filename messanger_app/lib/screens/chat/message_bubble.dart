import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../profile_screen.dart';
import '../../config/app_config.dart';
import '../../services/link_launcher.dart';
import '../../widgets/linkified_text.dart';
import '../../widgets/message_status_icon.dart';
import '../../widgets/voice_message_player.dart';

import '../../models/message.dart';
import '../../models/message_reaction.dart';
import '../../models/member.dart';
import '../../theme/app_theme.dart';

class ChatMessageBubbleWidget extends StatelessWidget {
  final Message message;
  final int? myId;
  final String timeString;
  final String status;
  final int? editingMessageId;
  final int selectedCount;
  final bool isHighlighted;
  final void Function(Rect? anchor)? onTap;
  final VoidCallback? onLongPress;

  /// Двойной тап — быстрая реакция ❤️.
  final VoidCallback? onDoubleTap;

  final VoidCallback? onDeleteTemp;
  final void Function(Message replyTo)? onQuoteTap;
  final void Function(String imageUrl)? onImageTap;
  final void Function(String fileUrl, String fileName)? onFileTap;

  /// Тап по фотографии альбома: открыть просмотрщик на выбранном снимке.
  final void Function(List<String> urls, int index)? onAlbumTap;

  /// Тап по чипу реакции: поставить, снять или заменить свою реакцию.
  final void Function(String emoji)? onReactionTap;

  const ChatMessageBubbleWidget({
    super.key,
    required this.message,
    this.myId,
    required this.timeString,
    required this.status,
    this.editingMessageId,
    required this.selectedCount,
    this.isHighlighted = false,
    this.onTap,
    this.onLongPress,
    this.onDoubleTap,
    this.onDeleteTemp,
    this.onQuoteTap,
    this.onImageTap,
    this.onFileTap,
    this.onAlbumTap,
    this.onReactionTap,
  });

  static const double _maxImageSize = 200.0;

  bool get _isMe => message.sender.id == myId;
  bool get _isForwarding => message.isForwarding;
  bool get _hasImage => message.hasImage;
  bool get _hasAlbum => message.attachments.length > 1;
  bool get _hasFile => message.hasFile;
  bool get _hasVoice => message.hasVoice;

  String _formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes Б';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} КБ';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} МБ';
  }

  Widget _buildReplyHeader(BuildContext context, Message replied) {
    final t = context.app;
    final authorName = replied.sender.id == myId ? 'Вы' : replied.sender.name;

    final text = replied.content.replaceAll('\n', ' ');
    final previewText = text.isNotEmpty
        ? text
        : replied.hasVoice
        ? 'Голосовое сообщение'
        : replied.hasImage
        ? 'Фотография'
        : replied.hasFile
        ? 'Файл: ${replied.fileName}'
        : 'Пустое сообщение';

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onQuoteTap?.call(replied),
      child: Container(
        margin: const EdgeInsets.only(bottom: 6.0),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: t.textPrimary.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(6),
          border: Border(left: BorderSide(color: t.secondary, width: 2.5)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.reply, size: 13, color: t.textSecondary),
            const SizedBox(width: 4),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Ответ: $authorName',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: t.secondary.withValues(alpha: 0.9),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    previewText,
                    style: TextStyle(fontSize: 11, color: t.textSecondary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildForwardHeader(BuildContext context, Member originalSender) {
    final t = context.app;
    final avatarUrl = originalSender.avatarUrl;
    final forwardId = originalSender.id;
    final canOpenProfile = !_isForwarding;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: canOpenProfile
          ? () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ProfileScreen(userId: forwardId),
                ),
              );
            }
          : null,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 6.0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.forward,
              size: 14,
              color: t.textSecondary.withValues(alpha: 0.8),
            ),
            const SizedBox(width: 4),
            CircleAvatar(
              radius: 10,
              backgroundColor: t.divider,
              backgroundImage: avatarUrl != null
                  ? CachedNetworkImageProvider(
                      '${AppConfig.baseUrl}/$avatarUrl',
                      maxWidth: 40,
                      maxHeight: 40,
                    )
                  : null,
              child: avatarUrl != null
                  ? null
                  : Icon(Icons.person, size: 12, color: t.hint),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                originalSender.name,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: t.secondary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildImageContent(BuildContext context) {
    final t = context.app;
    final isLocal = message.isTemp;
    final rawUrl = message.imageUrl!;
    final displayUrl = isLocal
        ? rawUrl.replaceFirst('temp:', '')
        : '${AppConfig.baseUrl}$rawUrl';

    final image = ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: isLocal
          ? Stack(
              alignment: Alignment.center,
              children: [
                Image.file(
                  File(displayUrl),
                  width: _maxImageSize,
                  height: _maxImageSize,
                  fit: BoxFit.cover,
                  cacheWidth: 900,
                ),
                Container(
                  width: _maxImageSize,
                  height: _maxImageSize,
                  color: t.overlayDark,
                  child: Center(
                    child: CircularProgressIndicator(
                      color: t.textOnAccent,
                      strokeWidth: 3,
                    ),
                  ),
                ),
              ],
            )
          : CachedNetworkImage(
              imageUrl: displayUrl,
              width: _maxImageSize,
              height: _maxImageSize,
              fit: BoxFit.cover,
              memCacheWidth: 900,
              maxWidthDiskCache: 1200,
              placeholder: (_, _) => Container(
                width: _maxImageSize,
                height: _maxImageSize,
                color: t.divider,
              ),
              errorWidget: (_, _, _) => Container(
                width: _maxImageSize,
                height: _maxImageSize,
                color: t.surfaceVariant,
                child: Center(
                  child: Text(
                    'Изображение недоступно',
                    style: TextStyle(
                      fontStyle: FontStyle.italic,
                      color: t.hint,
                    ),
                  ),
                ),
              ),
            ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: () {
            if (selectedCount > 0) {
              onTap?.call(_anchorOf(context));
            } else if (!isLocal) {
              onImageTap?.call(displayUrl);
            }
          },
          child: SizedBox(
            width: _maxImageSize,
            height: _maxImageSize,
            child: image,
          ),
        ),
        // Подпись к одиночному фото — как у альбома, под снимком.
        if (message.content.isNotEmpty) ...[
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maxImageSize),
            child: Text(message.content, style: _textStyle(context)),
          ),
        ],
      ],
    );
  }

  /// Сетка альбома: 2 фото рядом, 3 — большое и два малых, 4 — квадрат,
  /// 5 — широкое сверху и четыре снизу.
  Widget _buildAlbumContent(BuildContext context) {
    final t = context.app;
    final urls = message.albumUrls;
    final count = urls.length;
    final isUploading = message.status == MessageStatus.sending;
    final progress = message.uploadProgress ?? 0;

    const gap = 3.0;
    const big = 172.0;
    const small = 130.0;

    Widget tile(int index, double w, double h) =>
        _albumTile(context, urls, index, w, h);

    final Widget grid;
    if (count == 2) {
      grid = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          tile(0, small, small),
          const SizedBox(width: gap),
          tile(1, small, small),
        ],
      );
    } else if (count == 3) {
      grid = Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          tile(0, big, big),
          const SizedBox(width: gap),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              tile(1, 88, 84.5),
              const SizedBox(height: gap),
              tile(2, 88, 84.5),
            ],
          ),
        ],
      );
    } else if (count == 4) {
      grid = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              tile(0, small, small),
              const SizedBox(width: gap),
              tile(1, small, small),
            ],
          ),
          const SizedBox(height: gap),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              tile(2, small, small),
              const SizedBox(width: gap),
              tile(3, small, small),
            ],
          ),
        ],
      );
    } else {
      grid = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          tile(0, 263, 138),
          const SizedBox(height: gap),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 1; i < count; i++) ...[
                if (i > 1) const SizedBox(width: gap),
                tile(i, 63.5, 60),
              ],
            ],
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          children: [
            grid,
            if (isUploading)
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: t.surface.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: t.divider),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Отправка ${(progress * 100).round()}%',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: t.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          SizedBox(
                            width: 110,
                            height: 3,
                            child: LinearProgressIndicator(
                              value: progress,
                              backgroundColor: t.surfaceVariant,
                              color: t.accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (message.content.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(message.content, style: _textStyle(context)),
        ],
        const SizedBox(height: 2),
        // Время и галочки прижимаем к правому краю, как у одиночного фото.
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: _buildMetaInfo(context),
        ),
      ],
    );
  }

  String _absoluteUrl(String url) =>
      url.startsWith('http://') || url.startsWith('https://')
          ? url
          : '${AppConfig.baseUrl}$url';

  Widget _albumTile(
    BuildContext context,
    List<String> urls,
    int index,
    double width,
    double height,
  ) {
    final t = context.app;
    final url = urls[index];
    final isTemp = url.startsWith('temp:');

    return GestureDetector(
      onTap: () {
        // Временные снимки ещё не на сервере — открывать нечего.
        if (isTemp) return;
        // Просмотрщику нужны абсолютные ссылки, иначе NetworkImage молчит.
        onAlbumTap?.call(
          [for (final item in urls) _absoluteUrl(item)],
          index,
        );
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: SizedBox(
          width: width,
          height: height,
          child: isTemp
              ? Image.file(
                  File(url.substring(5)),
                  fit: BoxFit.cover,
                  cacheWidth: 400,
                  errorBuilder: (_, _, _) =>
                      Container(color: t.surfaceVariant),
                )
              : CachedNetworkImage(
                  imageUrl: '${AppConfig.baseUrl}$url',
                  fit: BoxFit.cover,
                  placeholder: (_, _) => Container(color: t.surfaceVariant),
                  errorWidget: (_, _, _) =>
                      Container(color: t.surfaceVariant),
                ),
        ),
      ),
    );
  }

  Widget _buildFileContent(BuildContext context) {
    final t = context.app;
    final isLocal = message.isTemp;
    final rawUrl = message.fileUrl!;
    final fileName = message.fileName ?? 'Файл';
    final sizeBytes = message.fileSize;
    final displayUrl = isLocal
        ? rawUrl.replaceFirst('temp:', '')
        : '${AppConfig.baseUrl}$rawUrl';

    return GestureDetector(
      onTap: () {
        if (selectedCount > 0) {
          onTap?.call(_anchorOf(context));
        } else if (!isLocal) {
          onFileTap?.call(displayUrl, fileName);
        }
      },
      child: Container(
        constraints: const BoxConstraints(maxWidth: 240),
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isLocal ? Icons.hourglass_empty : Icons.description_outlined,
              size: 30,
              color: t.secondary,
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    fileName,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: t.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    isLocal
                        ? 'Загрузка…'
                        : (sizeBytes != null
                              ? _formatFileSize(sizeBytes)
                              : 'Нажмите, чтобы скачать'),
                    style: TextStyle(fontSize: 11, color: t.textSecondary),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static const double _metaHeight = 13;
  static const double _metaGap = 6;

  bool _isShortMessage(BuildContext context, double metaWidth) {
    final contentWidth = _measureTextWidth(
      context,
      message.content,
      _textStyle(context),
    );
    final maxContentWidth = MediaQuery.sizeOf(context).width * 0.7 - 20;
    return contentWidth + metaWidth + _metaGap <= maxContentWidth;
  }

  TextStyle _textStyle(BuildContext context) =>
      TextStyle(fontSize: 14, height: 1.3, color: context.app.textPrimary);

  double _measureTextWidth(BuildContext context, String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: null,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  double _metaWidth(BuildContext context) {
    final style = _metaStyle(context);
    var width = _measureTextWidth(context, timeString, style);
    if (message.isEdited) {
      width += 3 + _measureTextWidth(context, 'изм.', style);
    }
    if (_isMe && status.isNotEmpty && status != 'forwarding') {
      width += 3 + 13; // отступ + иконка статуса
    }
    return width + 2; // запас, чтобы плашка не обрезалась
  }

  Widget _buildTextWithMeta(BuildContext context) {
    final metaWidth = _metaWidth(context);
    final reserve =
        metaWidth + (_isShortMessage(context, metaWidth) ? _metaGap : 0);

    return Stack(
      children: [
        LinkifiedText(
          text: message.content,
          style: _textStyle(context),
          linkColor: context.app.secondary,
          reserve: reserve,
          reserveHeight: _metaHeight,
          onLinkTap: (uri) => _openLink(context, uri),
        ),
        PositionedDirectional(
          end: 0,
          bottom: 1,
          child: _buildMetaInfo(context),
        ),
      ],
    );
  }

  Future<void> _openLink(BuildContext context, String uri) async {
    final opened = await LinkLauncher.open(uri);
    if (opened || !context.mounted) return;

    await Clipboard.setData(ClipboardData(text: uri));
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Ссылка скопирована: $uri')));
  }

  Widget _buildVoiceContent() {
    final isLocal = message.isTemp;
    final duration = message.voiceDurationSeconds ?? 0;

    return VoiceMessagePlayer(
      voiceUrl: message.voiceUrl!,
      durationSeconds: duration,
      isMe: _isMe,
      isLocal: isLocal,
    );
  }

  TextStyle _metaStyle(BuildContext context) =>
      TextStyle(fontSize: 10.5, height: 1.0, color: context.app.textSecondary);

  Widget _buildMetaInfo(BuildContext context) {
    final showStatus = _isMe && status.isNotEmpty && status != 'forwarding';
    final style = _metaStyle(context);

    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.end,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (message.isEdited) ...[
          Text('изм.', style: style),
          const SizedBox(width: 3),
        ],
        Text(timeString, style: style),
        if (showStatus) ...[
          const SizedBox(width: 3),
          MessageStatusIcon(status: status, size: 13, isMe: _isMe),
        ],
      ],
    );
  }

  /// Глобальные координаты виджета — якорь для контекстного меню.
  Rect? _anchorOf(BuildContext context) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  Widget _buildSelectionCheckbox(BuildContext context) {
    final t = context.app;
    final isSelected = message.isSelected;
    return SizedBox(
      width: 30,
      height: 30,
      child: Center(
        child: GestureDetector(
          onTap: onTap == null ? null : () => onTap!(_anchorOf(context)),
          child: Icon(
            isSelected ? Icons.check_circle : Icons.circle_outlined,
            size: 24,
            color: isSelected ? t.secondary : t.hint,
          ),
        ),
      ),
    );
  }

  Widget _buildDeleteForwarding(BuildContext context) {
    return SizedBox(
      width: 30,
      height: 30,
      child: Center(
        child: GestureDetector(
          onTap: onDeleteTemp,
          child: Icon(Icons.remove_circle, size: 24, color: context.app.error),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.app;
    final forwardFrom = message.forward;
    final hasForwardHeader = forwardFrom != null;
    final replyPayload = message.reply;
    final hasReplyHeader = replyPayload != null && replyPayload.isNotEmpty;
    final hasImage = _hasImage;
    final hasFile = _hasFile;
    final hasVoice = _hasVoice;

    final baseBubbleColor =
        _isMe && message.id != null && editingMessageId == message.id
        ? t.bubbleEditing
        : (_isMe ? t.bubbleMine : t.bubbleTheirs);
    // Подсветка найденного сообщения: заливка поверх цвета пузыря.
    final bubbleColor = isHighlighted
        ? Color.alphaBlend(t.accent.withValues(alpha: 0.35), baseBubbleColor)
        : baseBubbleColor;

    final String contentDescription;
    if (hasVoice) {
      contentDescription = 'Голосовое сообщение, $timeString';
    } else if (hasImage) {
      contentDescription = 'Фотография, $timeString';
    } else if (hasFile) {
      contentDescription = 'Файл ${message.fileName ?? ''}, $timeString';
    } else {
      contentDescription =
          '${message.content}. $timeString. ${_isMe ? "Отправлено вами" : ""}';
    }

    final bubble = Opacity(
      opacity: _isForwarding ? 0.4 : 1.0,
      child: Semantics(
        label: contentDescription,
        button: true,
        excludeSemantics: true,
        child: GestureDetector(
          onTap: onTap == null
              ? null
              : () {
                  // Якорь для контекстного меню: где именно лежит пузырь,
                  // чтобы карточка открылась рядом с ним.
                  final box = context.findRenderObject() as RenderBox?;
                  final rect = box != null && box.hasSize
                      ? box.localToGlobal(Offset.zero) & box.size
                      : null;
                  onTap!(rect);
                },
          onLongPress: onLongPress,
          onDoubleTap: onDoubleTap,
          excludeFromSemantics: true,
          child: Container(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width * 0.7,
            ),
            margin: EdgeInsets.symmetric(
              vertical: 4,
              horizontal: selectedCount > 0 ? 4.0 : 8.0,
            ),
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
            decoration: BoxDecoration(
              color: bubbleColor,
              borderRadius: BorderRadius.circular(8),
            ),
            child: IntrinsicWidth(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (hasForwardHeader)
                    _buildForwardHeader(context, Member.fromMap(forwardFrom)),
                  if (hasReplyHeader)
                    _buildReplyHeader(context, Message.fromJson(replyPayload)),
                  if (!_hasAlbum && !hasImage && !hasFile && !hasVoice)
                    _buildTextWithMeta(context)
                  else ...[
                    if (_hasAlbum)
                      _buildAlbumContent(context)
                    else if (hasImage)
                      _buildImageContent(context)
                    else if (hasFile)
                      _buildFileContent(context)
                    else
                      _buildVoiceContent(),
                    if (!_hasAlbum) const SizedBox(height: 2),
                    if (!_hasAlbum) _buildMetaInfo(context),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );

    return Row(
      mainAxisAlignment: _isMe
          ? MainAxisAlignment.end
          : MainAxisAlignment.start,
      children: [
        if (selectedCount > 0 && !_isMe)
          Padding(
            padding: const EdgeInsets.only(left: 4.0),
            child: _buildSelectionCheckbox(context),
          ),
        Flexible(
          child: Column(
            crossAxisAlignment:
                _isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              bubble,
              if (message.reactions.isNotEmpty && selectedCount == 0)
                _buildReactions(context),
            ],
          ),
        ),
        if (selectedCount > 0 && _isMe)
          Padding(
            padding: const EdgeInsets.only(right: 4.0),
            child: _buildSelectionCheckbox(context),
          ),
        if (_isForwarding)
          Padding(
            padding: const EdgeInsets.only(right: 4.0),
            child: _buildDeleteForwarding(context),
          ),
      ],
    );
  }

  /// Чипы реакций под пузырём.
  ///
  /// Пока реакций на сообщении не больше трёх, показываем аватарки тех, кто
  /// поставил; если больше — цифры. Подсвечивается только чип со своей
  /// реакцией.
  Widget _buildReactions(BuildContext context) {
    final total = message.reactions.fold<int>(0, (sum, r) => sum + r.count);
    final showAvatars = total <= 3;

    return Padding(
      padding: EdgeInsets.only(
        top: 1,
        bottom: 2,
        left: _isMe ? 0 : 10,
        right: _isMe ? 10 : 0,
      ),
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        alignment: _isMe ? WrapAlignment.end : WrapAlignment.start,
        children: [
          for (final reaction in message.reactions)
            _ReactionChip(
              key: ValueKey(reaction.emoji),
              reaction: reaction,
              myId: myId,
              showAvatars: showAvatars,
              onTap: onReactionTap == null
                  ? null
                  : () => onReactionTap!(reaction.emoji),
            ),
        ],
      ),
    );
  }
}

/// Чип реакции: эмодзи и либо аватарки поставивших, либо счётчик.
///
/// Появляется с пружинкой, а при изменении реакции (поставили, сняли,
/// добавили ещё одну) коротко «подпрыгивает». При включённом в системе
/// «уменьшении движения» анимация отключается.
class _ReactionChip extends StatefulWidget {
  const _ReactionChip({
    super.key,
    required this.reaction,
    required this.myId,
    required this.showAvatars,
    this.onTap,
  });

  final MessageReaction reaction;
  final int? myId;
  final bool showAvatars;
  final VoidCallback? onTap;

  @override
  State<_ReactionChip> createState() => _ReactionChipState();
}

class _ReactionChipState extends State<_ReactionChip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scale;
  late final Animation<double> _lift;
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    );

    _scale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(begin: 0.82, end: 1.12)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 55,
      ),
      TweenSequenceItem(
        tween: Tween(begin: 1.12, end: 1.0)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 45,
      ),
    ]).animate(_controller);

    // Эмодзи подпрыгивает чуть сильнее чипа — это и читается как отклик.
    _lift = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(begin: 0.0, end: -3.0)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 45,
      ),
      TweenSequenceItem(
        tween: Tween(begin: -3.0, end: 0.0)
            .chain(CurveTween(curve: Curves.easeIn)),
        weight: 55,
      ),
    ]).animate(_controller);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.of(context).disableAnimations;
    if (_reduceMotion) {
      _controller.value = 1;
    } else if (!_controller.isAnimating && _controller.value == 0) {
      _controller.forward();
    }
  }

  @override
  void didUpdateWidget(covariant _ReactionChip oldWidget) {
    super.didUpdateWidget(oldWidget);
    final changed =
        oldWidget.reaction.count != widget.reaction.count ||
        oldWidget.reaction.emoji != widget.reaction.emoji;
    if (changed && !_reduceMotion) _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.app;
    final mine = widget.reaction.isMine(widget.myId);
    final users = widget.reaction.users.take(3).toList();

    return ScaleTransition(
      scale: _scale,
      child: GestureDetector(
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: mine ? t.accent.withValues(alpha: 0.16) : t.surfaceVariant,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: mine ? t.accent : t.divider),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedBuilder(
                animation: _lift,
                builder: (context, child) => Transform.translate(
                  offset: Offset(0, _lift.value),
                  child: child,
                ),
                child: Text(
                  widget.reaction.emoji,
                  style: const TextStyle(fontSize: 14),
                ),
              ),
              if (widget.showAvatars && users.isNotEmpty) ...[
                const SizedBox(width: 6),
                SizedBox(
                  width: 20 + (users.length - 1) * 14,
                  height: 20,
                  child: Stack(
                    children: [
                      for (var i = 0; i < users.length; i++)
                        Positioned(
                          left: i * 14.0,
                          child: _ReactionAvatar(user: users[i]),
                        ),
                    ],
                  ),
                ),
              ] else ...[
                const SizedBox(width: 5),
                Text(
                  '${widget.reaction.count}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: mine ? t.accent : t.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ReactionAvatar extends StatelessWidget {
  const _ReactionAvatar({required this.user});

  final Member user;

  @override
  Widget build(BuildContext context) {
    final t = context.app;
    final avatar = user.avatarUrl;

    return SizedBox(
      width: 20,
      height: 20,
      child: ClipOval(
        child: avatar == null || avatar.isEmpty
            ? Container(
                color: t.secondary,
                alignment: Alignment.center,
                child: Text(
                  user.name.isNotEmpty ? user.name[0].toUpperCase() : '?',
                  style: TextStyle(fontSize: 10, color: t.textOnAccent),
                ),
              )
            : CachedNetworkImage(
                imageUrl: '${AppConfig.baseUrl}/$avatar',
                width: 20,
                height: 20,
                fit: BoxFit.cover,
                errorWidget: (_, _, _) => Container(color: t.secondary),
              ),
      ),
    );
  }
}
