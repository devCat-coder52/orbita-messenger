import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../config/app_config.dart';
import '../../models/message.dart';
import '../../services/socket_service.dart';
import '../../theme/app_theme.dart';

class ChatMessageActions {
  const ChatMessageActions();

  void onMessageTap({
    required BuildContext context,
    required Message message,
    required int? myId,
    required List<Message> messages,
    required bool isEditingThis,
    required Rect? anchor,
    required VoidCallback onReply,
    required VoidCallback onEdit,
    required ValueChanged<Message> onDelete,
    required VoidCallback onToggleSelection,
    required void Function(String emoji) onReact,
  }) {
    final hasForwarding = messages.any((m) => m.isForwarding);
    final hasSelected = messages.any((m) => m.isSelected);

    if (hasForwarding) return;

    if (hasSelected) {
      onToggleSelection();
      return;
    }

    _showMessageMenu(
      context: context,
      message: message,
      myId: myId,
      isEditingThis: isEditingThis,
      anchor: anchor,
      onReply: onReply,
      onEdit: onEdit,
      onDelete: onDelete,
      onReact: onReact,
    );
  }

  /// Карточка у сообщения: список действий слева, выбор реакции справа.
  void _showMessageMenu({
    required BuildContext context,
    required Message message,
    required int? myId,
    required bool isEditingThis,
    required Rect? anchor,
    required VoidCallback onReply,
    required VoidCallback onEdit,
    required ValueChanged<Message> onDelete,
    required void Function(String emoji) onReact,
  }) {
    final t = context.app;
    final overlay = Overlay.of(context);
    final screen = MediaQuery.sizeOf(context);

    const emojiWidth = 56.0;
    const menuPadding = 16.0;
    const iconSlot = 28.0;
    const itemHeight = 40.0;

    final isMine = myId != null && message.sender.id == myId;
    final canEdit = isMine && message.type == MessageType.text;

    // Копировать можно любое сообщение — и своё, и чужое. Если текста нет,
    // копируем ссылку на вложение, чтобы пункт не пропадал на медиа.
    final attachmentUrl =
        message.imageUrl ?? message.fileUrl ?? message.voiceUrl;
    final copyPayload = message.content.isNotEmpty
        ? message.content
        : (attachmentUrl == null
              ? ''
              : '${AppConfig.baseUrl}$attachmentUrl');
    final canCopy = copyPayload.isNotEmpty;

    final items = <_MenuEntry>[
      _MenuEntry(Icons.reply, 'Ответить', onReply),
      if (canCopy)
        _MenuEntry(Icons.copy, 'Копировать', () {
          Clipboard.setData(ClipboardData(text: copyPayload));
        }),
      if (canEdit)
        _MenuEntry(
          isEditingThis ? Icons.close : Icons.edit,
          isEditingThis ? 'Отменить' : 'Изменить',
          onEdit,
        ),
      _MenuEntry(
        Icons.delete_outline,
        'Удалить',
        () => onDelete(message),
        danger: true,
      ),
    ];

    // Ширина — по самому длинному пункту, высота — по числу пунктов.
    final labelStyle = TextStyle(fontSize: 14, color: t.textPrimary);
    var maxLabelWidth = 0.0;
    for (final item in items) {
      final painter = TextPainter(
        text: TextSpan(text: item.label, style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      if (painter.width > maxLabelWidth) maxLabelWidth = painter.width;
      painter.dispose();
    }

    final menuWidth = menuPadding + iconSlot + maxLabelWidth + menuPadding;
    final cardWidth = menuWidth + 1 + emojiWidth;
    final height = items.length * itemHeight + 12;

    // Карточка открывается с той стороны от сообщения, где есть место.
    var left = (anchor?.right ?? screen.width / 2) + 8;
    if (left + cardWidth > screen.width - 8) {
      left = (anchor?.left ?? screen.width / 2) - 8 - cardWidth;
    }
    left = left.clamp(8.0, screen.width - cardWidth - 8);

    var top = (anchor?.top ?? screen.height / 2) - 20;
    top = top.clamp(8.0, screen.height - height - 8);

    late OverlayEntry entry;
    void close() {
      if (entry.mounted) entry.remove();
    }

    entry = OverlayEntry(
      builder: (overlayContext) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              onTap: close,
              behavior: HitTestBehavior.opaque,
              child: Container(color: Colors.black.withValues(alpha: 0.25)),
            ),
          ),
          Positioned(
            left: left,
            top: top,
            child: Material(
              color: Colors.transparent,
              child: Container(
                width: cardWidth,
                height: height,
                decoration: BoxDecoration(
                  color: t.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: t.divider),
                  boxShadow: [
                    BoxShadow(
                      color: t.shadow.withValues(alpha: 0.25),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Row(
                    children: [
                      SizedBox(
                        width: menuWidth,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            for (final item in items)
                              InkWell(
                                onTap: () {
                                  close();
                                  item.onTap();
                                },
                                child: SizedBox(
                                  height: itemHeight,
                                  child: Row(
                                    children: [
                                      const SizedBox(width: menuPadding),
                                      Icon(
                                        item.icon,
                                        size: 18,
                                        color: item.danger
                                            ? t.error
                                            : t.textSecondary,
                                      ),
                                      const SizedBox(width: 10),
                                      Text(
                                        item.label,
                                        style: TextStyle(
                                          fontSize: 14,
                                          color: item.danger
                                              ? t.error
                                              : t.textPrimary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      Container(width: 1, color: t.divider),
                      SizedBox(
                        width: emojiWidth,
                        child: _ScrollableEmojiColumn(
                          onSelected: (emoji) {
                            close();
                            onReact(emoji);
                          },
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
    );

    overlay.insert(entry);
  }

  void toggleSelection(Message message, VoidCallback onChanged) {
    message.isSelected = !message.isSelected;
    onChanged();
  }

  void clearSelection(List<Message> messages, VoidCallback onChanged) {
    for (final message in messages) {
      message.isSelected = false;
    }
    onChanged();
  }

  Message? startReply(Message message) {
    if (message.id == null || message.isForwarding || message.isSystem) {
      return null;
    }
    return message.copyWith(reply: null, forward: null);
  }

  Future<void> showDeleteConfirmation({
    required BuildContext context,
    required Message message,
    required int chatId,
    required int? myId,
    required ValueChanged<bool> onDelete,
  }) async {
    final t = context.app;
    final isMine = myId != null && message.sender.id == myId;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Удаление сообщения'),
        content: Text(
          isMine
              ? 'Вы хотите удалить это сообщение?'
              : 'Это сообщение другого человека. Удалить его можно только у себя.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              onDelete(true);
            },
            child: Text('Удалить для меня', style: TextStyle(color: t.error)),
          ),
          if (isMine)
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
                onDelete(false);
              },
              child: Text('Удалить для всех', style: TextStyle(color: t.error)),
            ),
        ],
      ),
    );
  }

  Future<({bool confirmed, String? error})> deleteSelected({
    required BuildContext context,
    required List<Message> selectedMessages,
    required int chatId,
    required int? myId,
    VoidCallback? onConfirmed,
  }) async {
    if (selectedMessages.isEmpty) return (confirmed: false, error: null);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Удаление сообщений'),
        content: Text(
          'Вы уверены, что хотите удалить выбранные сообщения: '
          '${selectedMessages.length}? Это действие нельзя отменить.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: ElevatedButton.styleFrom(backgroundColor: context.app.error),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );

    if (confirmed != true) return (confirmed: false, error: null);

    // Сначала убираем сообщения из списка, затем сообщаем серверу.
    onConfirmed?.call();

    try {
      for (final message in selectedMessages.where((m) => m.id != null)) {
        // Чужое сообщение удаляем только у себя.
        final isLocal = myId != null && message.sender.id != myId;
        final result = await SocketService.deleteMessage(
          message.id!,
          chatId,
          isLocal,
        );
        if (!result.ok) {
          return (
            confirmed: true,
            error: 'Ошибка при удалении: ${result.error}',
          );
        }
      }
      return (confirmed: true, error: null);
    } catch (e) {
      return (confirmed: true, error: 'Ошибка при удалении: $e');
    }
  }

  List<Message> buildForwardCopies({
    required List<Message> selectedMessages,
    required dynamic sender,
  }) {
    final timeCreate = DateTime.now().millisecondsSinceEpoch;
    return [
      for (final (i, message) in selectedMessages.indexed)
        Message(
          sender: sender,
          content: message.content,
          timeCreate: timeCreate + i,
          status: MessageStatus.forwarding,
          imageUrl: message.imageUrl,
          fileUrl: message.fileUrl,
          fileName: message.fileName,
          fileSize: message.fileSize,
          voiceUrl: message.voiceUrl,
          voiceDurationSeconds: message.voiceDurationSeconds,
          forward: message.sender.toMap(),
        ),
    ];
  }
}

/// Колонка эмодзи внутри карточки меню.
///
/// Не влезает по высоте — прокручивается пальцем. Индикатор прокрутки не
/// показываем: о скрытых эмодзи говорят затухания сверху и снизу, причём
/// каждое включается только когда с той стороны действительно есть контент.
class _ScrollableEmojiColumn extends StatefulWidget {
  const _ScrollableEmojiColumn({required this.onSelected});

  final ValueChanged<String> onSelected;

  @override
  State<_ScrollableEmojiColumn> createState() => _ScrollableEmojiColumnState();
}

class _ScrollableEmojiColumnState extends State<_ScrollableEmojiColumn> {
  static const List<String> _emojis = ['👍', '❤️', '😂', '😮', '😢', '🔥'];
  static const double _cellHeight = 35;

  final ScrollController _controller = ScrollController();
  bool _canScrollUp = false;
  bool _canScrollDown = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_updateEdges);
    // После первой раскладки узнаём, помещается ли колонка целиком.
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateEdges());
  }

  @override
  void dispose() {
    _controller.removeListener(_updateEdges);
    _controller.dispose();
    super.dispose();
  }

  void _updateEdges() {
    if (!_controller.hasClients) return;

    final position = _controller.position;
    final up = position.pixels > 0.5;
    final down = position.pixels < position.maxScrollExtent - 0.5;

    if (up != _canScrollUp || down != _canScrollDown) {
      setState(() {
        _canScrollUp = up;
        _canScrollDown = down;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = ListView.builder(
      controller: _controller,
      physics: const ClampingScrollPhysics(),
      padding: const EdgeInsets.symmetric(vertical: 2),
      itemExtent: _cellHeight,
      itemCount: _emojis.length,
      itemBuilder: (context, index) {
        final emoji = _emojis[index];
        return InkWell(
          onTap: () => widget.onSelected(emoji),
          child: Center(
            child: Text(emoji, style: const TextStyle(fontSize: 20)),
          ),
        );
      },
    );

    return ScrollConfiguration(
      // Полосу прокрутки не показываем ни на одной платформе.
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: ShaderMask(
        shaderCallback: (rect) => LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            _canScrollUp ? Colors.transparent : Colors.white,
            Colors.white,
            Colors.white,
            _canScrollDown ? Colors.transparent : Colors.white,
          ],
          stops: const [0.0, 0.14, 0.86, 1.0],
        ).createShader(rect),
        blendMode: BlendMode.dstIn,
        child: list,
      ),
    );
  }
}

/// Пункт контекстного меню сообщения.
class _MenuEntry {
  const _MenuEntry(this.icon, this.label, this.onTap, {this.danger = false});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;
}
