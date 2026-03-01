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

  Future<void> addComic(
    String folderPath, {
    String? customName,
    bool isMultiChapter = false,
  }) async {
    // 1. 设置加载状态，让主页知道在忙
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

      // 2. 扫描封面（异步扫描，不卡UI）
      String? coverPath;
      final List<FileSystemEntity> entities = await directory.list().toList();

      // 深度扫描逻辑：如果是多章节模式，尝试进子目录找第一张图做封面
      for (var entity in entities) {
        if (entity is File) {
          final ext = p.extension(entity.path).toLowerCase();
          if (['.jpg', '.jpeg', '.png', '.webp'].contains(ext)) {
            coverPath = entity.path;
            break;
          }
        } else if (entity is Directory && coverPath == null) {
          // 在第一个子文件夹里找图
          try {
            final subEntities = await entity.list().toList();
            for (var sub in subEntities) {
              if (sub is File) {
                final ext = p.extension(sub.path).toLowerCase();
                if (['.jpg', '.jpeg', '.png', '.webp'].contains(ext)) {
                  coverPath = sub.path;
                  break;
                }
              }
            }
          } catch (_) {}
        }
      }

      final newComic = Comic(
        id: id,
        title: name,
        path: folderPath,
        coverPath: coverPath,
        dateAdded: DateTime.now(),
        lastReadDate: DateTime.now(),
      );

      // 3. 插入数据并持久化
      _comics.insert(0, newComic);
      await StorageService.saveComics(_comics);
      debugPrint('漫画已保存: $name');
    } catch (e) {
      debugPrint('ComicProvider.addComic 报错: $e');
      rethrow;
    } finally {
      // 4. 无论成功失败，恢复加载状态并通知 UI 刷新
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<List<Chapter>> getChapters(Comic comic) async {
    final directory = Directory(comic.path);
    if (!await directory.exists()) return [];

    List<Chapter> chapters = [];

    // 扫描根目录图片
    final imagesInRoot = await _getImagesInDirectory(directory);
    if (imagesInRoot.isNotEmpty) {
      chapters.add(
        Chapter(
          id: comic.id,
          title: comic.title,
          path: comic.path,
          pagePaths: imagesInRoot,
        ),
      );
    }

    // 扫描子目录（章节）
    final entities = await directory.list().toList();
    for (var entity in entities) {
      if (entity is Directory) {
        final images = await _getImagesInDirectory(entity);
        if (images.isNotEmpty) {
          chapters.add(
            Chapter(
              id: const Uuid().v4(),
              title: p.basename(entity.path),
              path: entity.path,
              pagePaths: images,
            ),
          );
        }
      }
    }

    // 排序
    chapters.sort((a, b) => SortUtils.compareNatural(a.title, b.title));
    return chapters;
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
