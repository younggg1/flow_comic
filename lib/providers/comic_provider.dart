import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import 'package:path/path.dart' as p;
import '../models/comic.dart';
import '../services/storage_service.dart';
import '../utils/sort_utils.dart';

class ComicProvider with ChangeNotifier {
  List<Comic> _comics = [];
  bool _isLoading = false;

  List<Comic> get comics => _comics;
  bool get isLoading => _isLoading;

  ComicProvider() {
    _loadFromStorage();
  }

  Future<void> _loadFromStorage() async {
    _isLoading = true;
    notifyListeners();
    _comics = await StorageService.loadComics();
    _isLoading = false;
    notifyListeners();
  }

  Future<void> addComic(String folderPath, {String? customName}) async {
    _isLoading = true;
    notifyListeners();

    try {
      final directory = Directory(folderPath);
      if (!await directory.exists()) {
        throw Exception('文件夹不存在: $folderPath');
      }

      final String name = customName?.isNotEmpty == true
          ? customName!
          : p.basename(folderPath);
      final String id = const Uuid().v4();

      // 扫描封面：取当前目录第一张图片
      String? coverPath;
      final List<FileSystemEntity> entities = await directory.list().toList();
      // 排序后取第一张，保证是自然顺序里的第一页
      final images =
          entities
              .whereType<File>()
              .where(
                (f) => [
                  '.jpg',
                  '.jpeg',
                  '.png',
                  '.webp',
                ].contains(p.extension(f.path).toLowerCase()),
              )
              .toList()
            ..sort(
              (a, b) => SortUtils.compareNatural(
                p.basename(a.path),
                p.basename(b.path),
              ),
            );
      if (images.isNotEmpty) coverPath = images.first.path;

      final newComic = Comic(
        id: id,
        title: name,
        path: folderPath,
        coverPath: coverPath,
        dateAdded: DateTime.now(),
        lastReadDate: DateTime.now(),
      );

      _comics.insert(0, newComic);
      await StorageService.saveComics(_comics);
      debugPrint('漫画已保存: $name');
    } catch (e) {
      debugPrint('ComicProvider.addComic 报错: $e');
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<List<Chapter>> getChapters(Comic comic) async {
    final directory = Directory(comic.path);
    if (!await directory.exists()) return [];

    // 只扫当前目录的图片，不深入子目录
    final images = await _getImagesInDirectory(directory);
    if (images.isEmpty) return [];

    return [
      Chapter(
        id: comic.id,
        title: comic.title,
        path: comic.path,
        pagePaths: images,
      ),
    ];
  }

  Future<List<String>> _getImagesInDirectory(Directory dir) async {
    final List<String> images = [];
    try {
      final entities = await dir.list().toList();
      for (var entity in entities) {
        if (entity is File) {
          final ext = p.extension(entity.path).toLowerCase();
          if (['.jpg', '.jpeg', '.png', '.webp'].contains(ext)) {
            images.add(entity.path);
          }
        }
      }
      images.sort(
        (a, b) => SortUtils.compareNatural(p.basename(a), p.basename(b)),
      );
    } catch (e) {
      debugPrint('读取目录图片失败: $e');
    }
    return images;
  }

  void updateProgress(String comicId, String chapterId, int pageIndex) {
    final index = _comics.indexWhere((c) => c.id == comicId);
    if (index != -1) {
      _comics[index].lastReadChapterId = chapterId;
      _comics[index].lastReadPageIndex = pageIndex;
      _comics[index].lastReadDate = DateTime.now();
      StorageService.saveComics(_comics);
      notifyListeners();
    }
  }

  void removeComic(String id) {
    _comics.removeWhere((c) => c.id == id);
    StorageService.saveComics(_comics);
    notifyListeners();
  }
}
