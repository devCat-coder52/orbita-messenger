import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lottie/lottie.dart';

import '../../config/app_config.dart';
import '../../models/message.dart';
import '../../services/socket_service.dart';
import '../../theme/app_theme.dart';

/// Анимированные эмодзи из набора Noto Emoji (см. assets/emoji/README.md).
const Map<String, String> _emojiAssets = {
  '👍': 'assets/emoji/lottie/1f44d.json',
  '❤️': 'assets/emoji/lottie/2764_fe0f.json',
  '😂': 'assets/emoji/lottie/1f602.json',
  '😮': 'assets/emoji/lottie/1f62e.json',
  '😢': 'assets/emoji/lottie/1f622.json',
  '🔥': 'assets/emoji/lottie/1f525.json',
};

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
    required VoidCallback onForward,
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
      onForward: onForward,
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
    required VoidCallback onForward,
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
      // Альбом переслать пока нельзя: пересылка идёт через сокет и умеет
      // только одиночное вложение. Для альбома пункт не показываем,
      // иначе потерялись бы все фото, кроме первого.
      if (!message.hasAlbum)
        _MenuEntry(Icons.forward, 'Переслать', onForward),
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
            child: _MenuCard(
              items: items,
              width: cardWidth,
              menuWidth: menuWidth,
              emojiWidth: emojiWidth,
              height: height,
              itemHeight: itemHeight,
              menuPadding: menuPadding,
              onClose: close,
              onReact: onReact,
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

/// Карточка меню с анимацией появления.
///
/// Пункты и колонка эмодзи проявляются каскадом, сама карточка — с лёгким
/// масштабированием. При системном «уменьшении движения» анимация не играет.
class _MenuCard extends StatefulWidget {
  const _MenuCard({
    required this.items,
    required this.width,
    required this.menuWidth,
    required this.emojiWidth,
    required this.height,
    required this.itemHeight,
    required this.menuPadding,
    required this.onClose,
    required this.onReact,
  });

  final List<_MenuEntry> items;
  final double width;
  final double menuWidth;
  final double emojiWidth;
  final double height;
  final double itemHeight;
  final double menuPadding;
  final VoidCallback onClose;
  final ValueChanged<String> onReact;

  @override
  State<_MenuCard> createState() => _MenuCardState();
}

class _MenuCardState extends State<_MenuCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scale;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    );

    _scale = Tween(begin: 0.94, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );
    _opacity = Tween(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.55, curve: Curves.easeOut),
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _controller.value = 1;
    } else if (!_controller.isAnimating && _controller.value == 0) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Выбор эмодзи: закрываем меню, ставим реакцию и запускаем анимацию
  /// эмодзи в точке нажатия.
  void _selectEmoji(String emoji, Offset? position) {
    final overlay = Overlay.of(context, rootOverlay: true);
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final asset = _emojiAssets[emoji];

    widget.onClose();
    widget.onReact(emoji);

    if (asset == null || position == null || reduceMotion) return;

    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _EmojiBurst(
        asset: asset,
        center: position,
        onDone: () {
          if (entry.mounted) entry.remove();
        },
      ),
    );
    overlay.insert(entry);
  }

  Widget _staggered(int index, Widget child) {
    final start = (index * 0.07).clamp(0.0, 0.6);
    final animation = CurvedAnimation(
      parent: _controller,
      curve: Interval(
        start,
        (start + 0.45).clamp(0.0, 1.0),
        curve: Curves.easeOut,
      ),
    );
    return FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, 0.12),
          end: Offset.zero,
        ).animate(animation),
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.app;

    return ScaleTransition(
      scale: _scale,
      child: FadeTransition(
        opacity: _opacity,
        child: Material(
          color: Colors.transparent,
          child: Container(
            width: widget.width,
            height: widget.height,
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
                    width: widget.menuWidth,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (final (index, item) in widget.items.indexed)
                          _staggered(
                            index,
                            InkWell(
                              onTap: () {
                                widget.onClose();
                                item.onTap();
                              },
                              child: SizedBox(
                                height: widget.itemHeight,
                                child: Row(
                                  children: [
                                    SizedBox(width: widget.menuPadding),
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
                          ),
                      ],
                    ),
                  ),
                  Container(width: 1, color: t.divider),
                  SizedBox(
                    width: widget.emojiWidth,
                    child: _staggered(
                      widget.items.length,
                      _ScrollableEmojiColumn(
                        onSelected: _selectEmoji,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Колонка эмодзи внутри карточки меню.
///
/// Не влезает по высоте — прокручивается пальцем. Индикатор прокрутки не
/// показываем: о скрытых эмодзи говорят затухания сверху и снизу, причём
/// каждое включается только когда с той стороны действительно есть контент.
class _ScrollableEmojiColumn extends StatefulWidget {
  const _ScrollableEmojiColumn({required this.onSelected});

  /// Второй аргумент — глобальная точка нажатия: от неё стартует анимация.
  final void Function(String emoji, Offset? position) onSelected;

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
        return Builder(
          builder: (cellContext) => InkWell(
            onTap: () {
              final box = cellContext.findRenderObject() as RenderBox?;
              final position = box != null && box.hasSize
                  ? box.localToGlobal(box.size.center(Offset.zero))
                  : null;
              widget.onSelected(emoji, position);
            },
            child: Center(
              child: Text(emoji, style: const TextStyle(fontSize: 20)),
            ),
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

/// Одноразовая анимированная эмодзи в точке нажатия.
///
/// Появляется поверх экрана, где только что закрылось меню: так выбор
/// реакции читается как действие, а не как мгновенная подмена картинки.
class _EmojiBurst extends StatefulWidget {
  const _EmojiBurst({
    required this.asset,
    required this.center,
    required this.onDone,
  });

  final String asset;
  final Offset center;
  final VoidCallback onDone;

  @override
  State<_EmojiBurst> createState() => _EmojiBurstState();
}

class _EmojiBurstState extends State<_EmojiBurst>
    with SingleTickerProviderStateMixin {
  static const double _size = 84;

  late final AnimationController _controller;
  late final Animation<double> _scale;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 680),
    );

    _scale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(
          begin: 0.45,
          end: 1.12,
        ).chain(CurveTween(curve: Curves.easeOutBack)),
        weight: 40,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: 1.12,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 25,
      ),
      TweenSequenceItem(tween: ConstantTween(1.0), weight: 35),
    ]).animate(_controller);

    _opacity = TweenSequence<double>([
      TweenSequenceItem(tween: ConstantTween(1.0), weight: 65),
      TweenSequenceItem(
        tween: Tween(
          begin: 1.0,
          end: 0.0,
        ).chain(CurveTween(curve: Curves.easeIn)),
        weight: 35,
      ),
    ]).animate(_controller);

    _controller.forward().whenComplete(() {
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: widget.center.dx - _size / 2,
      top: widget.center.dy - _size / 2 - 8,
      child: IgnorePointer(
        child: ScaleTransition(
          scale: _scale,
          child: FadeTransition(
            opacity: _opacity,
            child: SizedBox(
              width: _size,
              height: _size,
              child: Lottie.asset(
                widget.asset,
                fit: BoxFit.contain,
                repeat: false,
              ),
            ),
          ),
        ),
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
