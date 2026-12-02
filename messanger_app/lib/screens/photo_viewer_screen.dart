import 'package:flutter/material.dart';
import 'package:photo_view/photo_view.dart';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:io';
import '../utils/logger.dart';
import '../theme/app_theme.dart';

/// Просмотр фотографии или альбома: свайп листает снимки одного сообщения.
class PhotoViewerScreen extends StatefulWidget {
  const PhotoViewerScreen({
    super.key,
    required this.images,
    this.initialIndex = 0,
    this.fileName,
  });

  final List<String> images;
  final int initialIndex;
  final String? fileName;

  @override
  State<PhotoViewerScreen> createState() => _PhotoViewerScreenState();
}

class _PhotoViewerScreenState extends State<PhotoViewerScreen> {
  late final PageController _pageController;
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, widget.images.length - 1);
    _pageController = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  String get _currentUrl => widget.images[_index];

  Future<void> _savePhoto(BuildContext context) async {
    try {
      final dio = Dio();
      final tempDir = await getTemporaryDirectory();
      final fileName = 'orbita_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final filePath = '${tempDir.path}/$fileName';

      await dio.download(_currentUrl, filePath);

      Directory? externalDir;
      if (Platform.isAndroid) {
        externalDir = Directory('/storage/emulated/0/DCIM/Orbita');
      } else if (Platform.isIOS) {
        externalDir = await getApplicationDocumentsDirectory();
      }

      if (externalDir != null && !await externalDir.exists()) {
        await externalDir.create(recursive: true);
      }

      if (externalDir != null) {
        final newPath = '${externalDir.path}/$fileName';
        await File(filePath).copy(newPath);

        if (Platform.isAndroid) {
          try {
            await Process.run('am', [
              'broadcast',
              '-a',
              'android.intent.action.MEDIA_SCANNER_SCAN_FILE',
              '-d',
              'file://$newPath',
            ]);
          } catch (e) {
            log.e('Не удалось запустить MediaScanner: $e');
          }
        }
      }

      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Сохранено в DCIM/Orbita')));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ошибка сохранения: ${e.toString()}')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.app;
    final multiple = widget.images.length > 1;

    return Scaffold(
      backgroundColor: t.overlayDark,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: IconThemeData(color: t.splashForeground),
        title: multiple
            ? Text(
                '${_index + 1} / ${widget.images.length}',
                style: TextStyle(color: t.splashForeground, fontSize: 15),
              )
            : null,
        actions: [
          IconButton(
            tooltip: 'Сохранить фото',
            icon: const Icon(Icons.download),
            onPressed: () => _savePhoto(context),
          ),
        ],
      ),
      body: PageView.builder(
        controller: _pageController,
        itemCount: widget.images.length,
        onPageChanged: (index) => setState(() => _index = index),
        itemBuilder: (context, index) {
          final url = widget.images[index];
          return Center(
            child: PhotoView(
              imageProvider: NetworkImage(url),
              minScale: PhotoViewComputedScale.contained,
              maxScale: PhotoViewComputedScale.covered * 2,
              backgroundDecoration: BoxDecoration(color: t.overlayDark),
            ),
          );
        },
      ),
    );
  }
}
