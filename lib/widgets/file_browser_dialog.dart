import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

class FileBrowserDialog extends StatefulWidget {
  final String initialPath;
  final bool selectFolder;

  const FileBrowserDialog({
    super.key,
    this.initialPath = '/storage/emulated/0',
    this.selectFolder = true,
  });

  @override
  State<FileBrowserDialog> createState() => _FileBrowserDialogState();
}

class _FileBrowserDialogState extends State<FileBrowserDialog> {
  late Directory _currentDirectory;
  List<FileSystemEntity> _entities = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _currentDirectory = Directory(widget.initialPath);
    _loadDirectory();
  }

  Future<void> _loadDirectory() async {
    setState(() => _isLoading = true);
    try {
      if (await _currentDirectory.exists()) {
        final List<FileSystemEntity> list = await _currentDirectory
            .list()
            .toList();
        // 过滤：只显示文件夹和漫画图片
        _entities = list.where((e) {
          if (e is Directory) return !p.basename(e.path).startsWith('.');
          final ext = p.extension(e.path).toLowerCase();
          return ['.jpg', '.jpeg', '.png', '.webp', '.zip', '.cbz'].contains(ext);
        }).toList();

        // 排序：文件夹在前，文件名自然排序
        _entities.sort((a, b) {
          if (a is Directory && b is! Directory) return -1;
          if (a is! Directory && b is Directory) return 1;
          return a.path.toLowerCase().compareTo(b.path.toLowerCase());
        });
      }
    } catch (e) {
      debugPrint('Error loading dir: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _navigateBack() {
    if (_currentDirectory.path == '/storage/emulated/0' ||
        _currentDirectory.path == '/') {
      return;
    }
    setState(() {
      _currentDirectory = _currentDirectory.parent;
    });
    _loadDirectory();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Dialog.fullscreen(
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.pop(context),
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.selectFolder ? '选择漫画目录' : '选择图片'),
              Text(
                _currentDirectory.path.replaceAll(
                  '/storage/emulated/0',
                  '内部存储',
                ),
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 10),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
          actions: [
            if (_currentDirectory.path != '/storage/emulated/0' &&
                _currentDirectory.path != '/')
              IconButton(
                icon: const Icon(Icons.arrow_upward),
                onPressed: _navigateBack,
              ),
          ],
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _entities.isEmpty
            ? _buildEmptyState()
            : ListView.builder(
                itemCount: _entities.length,
                itemBuilder: (context, index) {
                  final entity = _entities[index];
                  final isDir = entity is Directory;
                  final ext = isDir ? '' : p.extension(entity.path).toLowerCase();
                  final isArchive = ['.zip', '.cbz'].contains(ext);
                  return ListTile(
                    leading: Icon(
                      isDir
                          ? Icons.folder
                          : isArchive
                              ? Icons.folder_zip_outlined
                              : Icons.image,
                      color: isDir
                          ? theme.colorScheme.primary
                          : isArchive
                              ? theme.colorScheme.secondary
                              : theme.colorScheme.outline,
                    ),
                    title: Text(p.basename(entity.path)),
                    subtitle: isDir
                        ? null
                        : Text(
                            isArchive ? 'ZIP 漫画包' : '',
                          ),
                    trailing: isArchive
                        ? const Icon(Icons.play_circle_outline, size: 20)
                        : null,
                    onTap: () {
                      if (isDir) {
                        setState(() => _currentDirectory = entity);
                        _loadDirectory();
                      } else if (isArchive) {
                        // 不管什么模式，点 zip 直接返回路径
                        Navigator.pop(context, entity.path);
                      } else {
                        if (!widget.selectFolder) {
                          Navigator.pop(context, entity.path);
                        }
                      }
                    },
                  );
                },
              ),
        bottomNavigationBar: widget.selectFolder
            ? Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainer,
                  border: Border(
                    top: BorderSide(color: theme.colorScheme.outlineVariant),
                  ),
                ),
                child: FilledButton.icon(
                  icon: const Icon(Icons.check_circle_outline),
                  label: const Text('选择当前文件夹'),
                  onPressed: () =>
                      Navigator.pop(context, _currentDirectory.path),
                ),
              )
            : null,
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.folder_open, size: 64, color: Colors.grey),
          const SizedBox(height: 16),
          const Text('文件夹为空或无法访问', style: TextStyle(color: Colors.grey)),
          TextButton(onPressed: _navigateBack, child: const Text('返回上一级')),
        ],
      ),
    );
  }
}
