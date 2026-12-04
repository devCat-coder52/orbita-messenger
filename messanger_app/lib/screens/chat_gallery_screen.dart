import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../config/app_config.dart';
import '../models/message.dart';
import '../theme/app_theme.dart';
import 'chat/media_handler.dart';
import 'photo_viewer_screen.dart';

/// Медиа чата: все фотографии и файлы в одном месте.
///
/// Показывает то, что уже загружено в ленту: отдельного запроса «вся история»
/// нет, поэтому в галерею попадают сообщения из загруженных страниц.
class ChatGalleryScreen extends StatelessWidget {
  const ChatGalleryScreen({super.key, required this.messages});

  final List<Message> messages;

  static const ChatMediaHandler _mediaHandler = ChatMediaHandler();

  List<String> get _photoUrls {
    final urls = <String>[];
    for (final message in messages) {
      if (message.attachments.length > 1) {
        urls.addAll(message.attachments.map((attachment) => attachment.url));
      } else if (message.hasImage) {
        urls.add(message.imageUrl!);
      }
    }
    return urls;
  }

  List<Message> get _files =>
      messages.where((message) => message.hasFile).toList();

  String _absolute(String url) =>
      url.startsWith('http://') || url.startsWith('https://')
          ? url
          : '${AppConfig.baseUrl}$url';

  String _formatSize(int? bytes) {
    if (bytes == null) return '';
    if (bytes < 1024) return '$bytes Б';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} КБ';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} МБ';
  }

  String _formatDate(int timeCreate) {
    final date = DateTime.fromMillisecondsSinceEpoch(timeCreate);
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    return '$day.$month.${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    final t = context.app;
    final photos = _photoUrls;
    final files = _files;

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: t.scaffoldBackground,
        appBar: AppBar(
          backgroundColor: t.headerBackground,
          foregroundColor: t.textOnHeader,
          title: const Text('Медиа'),
          bottom: TabBar(
            indicatorColor: t.accent,
            labelColor: t.textOnHeader,
            unselectedLabelColor: t.textOnHeaderDim,
            tabs: [
              Tab(text: 'Фото ${photos.length}'),
              Tab(text: 'Файлы ${files.length}'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            if (photos.isEmpty)
              _emptyState(t, 'Фотографий пока нет')
            else
              GridView.builder(
                padding: const EdgeInsets.all(8),
                gridDelegate:
                    const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      mainAxisSpacing: 4,
                      crossAxisSpacing: 4,
                    ),
                itemCount: photos.length,
                itemBuilder: (context, index) => GestureDetector(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => PhotoViewerScreen(
                        images: [for (final url in photos) _absolute(url)],
                        initialIndex: index,
                      ),
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: CachedNetworkImage(
                      imageUrl: _absolute(photos[index]),
                      fit: BoxFit.cover,
                      placeholder: (_, _) => Container(color: t.surfaceVariant),
                      errorWidget: (_, _, _) =>
                          Container(color: t.surfaceVariant),
                    ),
                  ),
                ),
              ),
            if (files.isEmpty)
              _emptyState(t, 'Файлов пока нет')
            else
              ListView.builder(
                itemCount: files.length,
                itemBuilder: (context, index) {
                  final message = files[index];
                  return ListTile(
                    leading: Icon(
                      Icons.description_outlined,
                      color: t.textSecondary,
                    ),
                    title: Text(
                      message.fileName ?? 'Файл',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: t.textPrimary),
                    ),
                    subtitle: Text(
                      [
                        _formatSize(message.fileSize),
                        _formatDate(message.timeCreate),
                      ].where((part) => part.isNotEmpty).join(' · '),
                      style: TextStyle(color: t.textSecondary, fontSize: 12),
                    ),
                    onTap: () async {
                      final error = await _mediaHandler.downloadAndOpenFile(
                        message.fileUrl!,
                        message.fileName ?? '',
                      );
                      if (error != null && context.mounted) {
                        ScaffoldMessenger.of(
                          context,
                        ).showSnackBar(SnackBar(content: Text(error)));
                      }
                    },
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _emptyState(AppTokens t, String text) {
    return Center(
      child: Text(
        text,
        style: TextStyle(color: t.textSecondary, fontSize: 14),
      ),
    );
  }
}
