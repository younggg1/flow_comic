import 'dart:io' as io;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../providers/comic_provider.dart';
import '../../providers/theme_provider.dart';
import '../../models/comic.dart';
import '../reader/reader_page.dart';
import 'package:path/path.dart' as p;
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import '../../widgets/file_browser_dialog.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    // 监听 Provider，确保 isLoading 时主页显示刷新转圈
    final comicProvider = context.watch<ComicProvider>();
    final themeProvider = context.watch<ThemeProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('漫阅', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: Icon(
              themeProvider.isDarkMode ? Icons.light_mode : Icons.dark_mode,
            ),
            onPressed: () => themeProvider.toggleTheme(),
          ),
        ],
      ),
      // 核心：如果有导入或者加载在进行，显示转圈，彻底解决“没反应”的假象
      body: comicProvider.isLoading
          ? const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('正在导入漫画，请稍等...'),
                ],
              ),
            )
          : comicProvider.comics.isEmpty
          ? _buildEmptyState(context)
          : _buildComicGrid(context, comicProvider.comics),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showAddOptions(context),
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.library_books_outlined,
            size: 80,
            color: Theme.of(context).colorScheme.primary.withOpacity(0.5),
          ),
          const SizedBox(height: 16),
          const Text(
            '尚未添加漫画',
            style: TextStyle(fontSize: 18, color: Colors.grey),
          ),
          const SizedBox(height: 8),
          ElevatedButton(
            onPressed: () => _showAddOptions(context),
            child: const Text('立即导入'),
          ),
        ],
      ),
    );
  }

  Widget _buildComicGrid(BuildContext context, List<Comic> comics) {
    return Padding(
      padding: const EdgeInsets.all(8.0),
      child: MasonryGridView.count(
        crossAxisCount: 2,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        itemCount: comics.length,
        itemBuilder: (context, index) {
          final comic = comics[index];
          return _buildComicCard(context, comic);
        },
      ),
    );
  }

  Widget _buildComicCard(BuildContext context, Comic comic) {
    return Card(
      clipBehavior: Clip.antiAlias,
      elevation: 2,
      child: InkWell(
        onTap: () => _openReader(context, comic),
        onLongPress: () => _showDeleteDialog(context, comic),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 0.7,
              child:
                  comic.coverPath != null &&
                      io.File(comic.coverPath!).existsSync()
                  ? Image.file(
                      io.File(comic.coverPath!),
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => _buildPlaceholder(),
                    )
                  : _buildPlaceholder(),
            ),
            Padding(
              padding: const EdgeInsets.all(8.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    comic.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '导入时间: ${_formatDate(comic.dateAdded)}',
                    style: TextStyle(
                      fontSize: 10,
                      color: Theme.of(context).hintColor,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlaceholder() {
    return Container(
      color: Colors.grey[200],
      child: const Center(
        child: Icon(Icons.broken_image, size: 40, color: Colors.grey),
      ),
    );
  }

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    if (now.difference(date).inDays == 0) return '今天';
    if (now.difference(date).inDays == 1) return '昨天';
    return '${date.year}-${date.month}-${date.day}';
  }

  void _showAddOptions(BuildContext context) {
    showModalBottomSheet(
      context: context,
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              '选择导入模式',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          ListTile(
            leading: const Icon(Icons.folder_open),
            title: const Text('添加单章漫画'),
            subtitle: const Text('文件夹里直属就是图片'),
            onTap: () {
              Navigator.pop(sheetContext);
              _importComic(context, isMultiChapter: false);
            },
          ),
          ListTile(
            leading: const Icon(Icons.create_new_folder_outlined),
            title: const Text('添加多章漫画'),
            subtitle: const Text('文件夹下包含多个话/章节'),
            onTap: () {
              Navigator.pop(sheetContext);
              _importComic(context, isMultiChapter: true);
            },
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Future<void> _importComic(
    BuildContext context, {
    required bool isMultiChapter,
  }) async {
    // 权限检查
    if (io.Platform.isAndroid) {
      final status = await Permission.manageExternalStorage.request();
      if (status.isDenied) {
        if (context.mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('请开启所有文件访问权限')));
        }
        return;
      }
    }

    try {
      // 1. 启动内置文件浏览器
      final String? selectedPath = await Navigator.push<String>(
        context,
        MaterialPageRoute(
          builder: (context) => const FileBrowserDialog(selectFolder: true),
        ),
      );

      if (selectedPath == null || !context.mounted) {
        debugPrint('选择取消或 context 不再挂载');
        return;
      }

      // 埋点点 1：路径回传
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('已选中目录: ${p.basename(selectedPath)}'),
          duration: const Duration(seconds: 1),
        ),
      );

      // 2. 稍微延迟等待路径弹窗消失，准备弹命名框
      await Future.delayed(const Duration(milliseconds: 300));

      if (!context.mounted) return;

      // 埋点点 2：准备对话框
      debugPrint('准备对话框: $selectedPath');

      String defaultName = p.basename(selectedPath);
      if (defaultName.isEmpty || defaultName == '0') defaultName = '未命名漫画';

      final String? customName = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) {
          final controller = TextEditingController(text: defaultName);
          return AlertDialog(
            title: const Text('漫画命名'),
            content: TextField(
              controller: controller,
              decoration: const InputDecoration(labelText: '给漫画起个名字'),
              autofocus: true,
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('取消'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, controller.text),
                child: const Text('确认导入'),
              ),
            ],
          );
        },
      );

      if (customName != null && context.mounted) {
        // 埋点点 3：开始调用 Provider
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('后台正在扫描，主页将进入加载状态...')));

        await context.read<ComicProvider>().addComic(
          selectedPath,
          customName: customName,
          isMultiChapter: isMultiChapter,
        );

        if (context.mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('导入完成: $customName')));
        }
      }
    } catch (e) {
      debugPrint('导入流程意外终止: $e');
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('错误提示: $e')));
      }
    }
  }

  void _openReader(BuildContext context, Comic comic) async {
    final chapters = await context.read<ComicProvider>().getChapters(comic);
    if (chapters.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('此目录下未发现漫画图片')));
      }
      return;
    }

    Chapter initialChapter = chapters.first;
    if (comic.lastReadChapterId != null) {
      initialChapter = chapters.firstWhere(
        (c) => c.id == comic.lastReadChapterId,
        orElse: () => chapters.first,
      );
    }

    if (context.mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => ReaderPage(
            comic: comic,
            chapters: chapters,
            initialChapter: initialChapter,
          ),
        ),
      );
    }
  }

  void _showDeleteDialog(BuildContext context, Comic comic) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('从列表中移除'),
        content: Text('确认移除 "${comic.title}" 吗？（仅移除主页记录，不会删除手机里的文件）'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () {
              context.read<ComicProvider>().removeComic(comic.id);
              Navigator.pop(context);
            },
            child: const Text('移除', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }
}
