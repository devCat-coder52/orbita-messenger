import 'dart:io';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Что возвращает экран превью: выбранные фото и подпись к пачке.
class AlbumSendRequest {
  const AlbumSendRequest({required this.files, required this.caption});

  final List<File> files;
  final String caption;
}

/// Превью альбома после системного выбора фотографий.
///
/// Отсюда можно убрать лишние снимки, увидеть, на сколько альбомов разобьётся
/// выбор, и добавить подпись. Порядок фотографий — порядок выбора.
class AlbumPreviewScreen extends StatefulWidget {
  const AlbumPreviewScreen({
    super.key,
    required this.files,
    this.maxPhotos = 20,
  });

  final List<File> files;
  final int maxPhotos;

  @override
  State<AlbumPreviewScreen> createState() => _AlbumPreviewScreenState();
}

class _AlbumPreviewScreenState extends State<AlbumPreviewScreen> {
  late final List<File> _files;
  final Set<int> _selected = {};
  final TextEditingController _captionController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _files = widget.files.take(widget.maxPhotos).toList();
    _selected.addAll(List.generate(_files.length, (index) => index));
  }

  @override
  void dispose() {
    _captionController.dispose();
    super.dispose();
  }

  List<File> get _selectedFiles =>
      [for (var i = 0; i < _files.length; i++) if (_selected.contains(i)) _files[i]];

  String _attachmentsWord(int count) {
    final mod100 = count % 100;
    final mod10 = count % 10;
    if (mod100 >= 11 && mod100 <= 14) return 'вложений';
    if (mod10 == 1) return 'вложение';
    if (mod10 >= 2 && mod10 <= 4) return 'вложения';
    return 'вложений';
  }

  void _toggle(int index) {
    setState(() {
      if (_selected.contains(index)) {
        _selected.remove(index);
      } else {
        _selected.add(index);
      }
    });
  }

  void _send() {
    final files = _selectedFiles;
    if (files.isEmpty) return;
    Navigator.of(context).pop(
      AlbumSendRequest(files: files, caption: _captionController.text.trim()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.app;
    final selected = _selected.length;

    return Scaffold(
      backgroundColor: t.scaffoldBackground,
      appBar: AppBar(
        backgroundColor: t.headerBackground,
        title: Text('Выбрано $selected'),
      ),
      body: Column(
        children: [
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.all(12),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 6,
                crossAxisSpacing: 6,
              ),
              itemCount: _files.length,
              itemBuilder: (context, index) {
                final isSelected = _selected.contains(index);
                return GestureDetector(
                  onTap: () => _toggle(index),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.file(
                          _files[index],
                          fit: BoxFit.cover,
                          cacheWidth: 400,
                        ),
                      ),
                      if (!isSelected)
                        Container(
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      Positioned(
                        top: 6,
                        right: 6,
                        child: Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isSelected ? t.accent : Colors.black45,
                            border: Border.all(
                              color: Colors.white,
                              width: 1.5,
                            ),
                          ),
                          child: isSelected
                              ? const Icon(
                                  Icons.check,
                                  size: 14,
                                  color: Colors.white,
                                )
                              : null,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Column(
                children: [
                  TextField(
                    controller: _captionController,
                    maxLines: 1,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                    style: TextStyle(color: t.textPrimary),
                    decoration: InputDecoration(
                      hintText: 'Подпись к вложениям',
                      hintStyle: TextStyle(color: t.hint),
                      filled: true,
                      fillColor: t.surfaceVariant,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton(
                      onPressed: selected == 0 ? null : _send,
                      style: FilledButton.styleFrom(
                        backgroundColor: t.accent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                      ),
                      child: Text(
                        selected == 0
                            ? 'Выберите фото'
                            : 'Отправить $selected ${_attachmentsWord(selected)}',
                        style: const TextStyle(fontSize: 15),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
