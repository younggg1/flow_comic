import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'package:battery_plus/battery_plus.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:intl/intl.dart';
import 'dart:async';

class ZipReaderPage extends StatefulWidget {
  final String zipPath; // ZIP 文件的物理路径

  const ZipReaderPage({super.key, required this.zipPath});

  @override
  State<ZipReaderPage> createState() => _ZipReaderPageState();
}

class _ZipReaderPageState extends State<ZipReaderPage> {
  // --- 图片数据 ---
  List<Uint8List> _pages = [];
  bool _isLoading = true;
  String? _error;

  // --- UI 状态 ---
  bool _showUI = true;
  int _currentPageIndex = 0;
  double _brightness = 0.5;
  int _batteryLevel = 100;
  String _currentTime = '';
  Timer? _uiTimer;
  late Timer _clockTimer;

  final ItemScrollController _scrollController = ItemScrollController();
  final ItemPositionsListener _positionsListener =
      ItemPositionsListener.create();
  final Battery _battery = Battery();

  @override
  void initState() {
    super.initState();
    _loadZip();
    _initBrightness();
    _initBattery();
    _startClock();
    _hideUIAfterDelay();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

    _positionsListener.itemPositions.addListener(() {
      final positions = _positionsListener.itemPositions.value;
      if (positions.isNotEmpty && mounted) {
        final top = positions.reduce(
          (a, b) => a.itemLeadingEdge.abs() < b.itemLeadingEdge.abs() ? a : b,
        );
        if (_currentPageIndex != top.index) {
          setState(() => _currentPageIndex = top.index);
        }
      }
    });
  }

  @override
  void dispose() {
    _clockTimer.cancel();
    _uiTimer?.cancel();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  /// 核心：直接把 ZIP 里的图片解压成 Uint8List 字节，不写磁盘
  Future<void> _loadZip() async {
    try {
      final bytes = await File(widget.zipPath).readAsBytes();
      final archive = ZipDecoder().decodeBytes(bytes);

      // 筛选图片文件并自然排序
      final imageFiles =
          archive.files.where((f) => f.isFile && _isImageFile(f.name)).toList()
            ..sort(
              (a, b) => _naturalCompare(p.basename(a.name), p.basename(b.name)),
            );

      final pages = imageFiles
          .map((f) => Uint8List.fromList(f.content as List<int>))
          .toList();

      if (mounted) {
        setState(() {
          _pages = pages;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '解压失败: $e';
          _isLoading = false;
        });
      }
    }
  }

  bool _isImageFile(String name) {
    final ext = p.extension(name).toLowerCase();
    return ['.jpg', '.jpeg', '.png', '.webp', '.gif'].contains(ext);
  }

  /// 简单的自然排序比较
  int _naturalCompare(String a, String b) {
    final regExp = RegExp(r'(\d+|\D+)');
    final aTokens = regExp.allMatches(a).map((m) => m.group(0)!).toList();
    final bTokens = regExp.allMatches(b).map((m) => m.group(0)!).toList();
    for (int i = 0; i < aTokens.length && i < bTokens.length; i++) {
      final aIsNum = int.tryParse(aTokens[i]) != null;
      final bIsNum = int.tryParse(bTokens[i]) != null;
      if (aIsNum && bIsNum) {
        final cmp = int.parse(aTokens[i]).compareTo(int.parse(bTokens[i]));
        if (cmp != 0) return cmp;
      } else {
        final cmp = aTokens[i].compareTo(bTokens[i]);
        if (cmp != 0) return cmp;
      }
    }
    return a.length.compareTo(b.length);
  }

  void _initBrightness() async {
    try {
      _brightness = await ScreenBrightness().current;
      if (mounted) setState(() {});
    } catch (_) {}
  }

  void _initBattery() async {
    try {
      _batteryLevel = await _battery.batteryLevel;
      if (mounted) setState(() {});
      _battery.onBatteryStateChanged.listen((_) async {
        final level = await _battery.batteryLevel;
        if (mounted) setState(() => _batteryLevel = level);
      });
    } catch (_) {}
  }

  void _startClock() {
    _currentTime = DateFormat('HH:mm').format(DateTime.now());
    _clockTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted)
        setState(
          () => _currentTime = DateFormat('HH:mm').format(DateTime.now()),
        );
    });
  }

  void _toggleUI() {
    setState(() {
      _showUI = !_showUI;
      if (_showUI) _hideUIAfterDelay();
    });
  }

  void _hideUIAfterDelay() {
    _uiTimer?.cancel();
    _uiTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && _showUI) setState(() => _showUI = false);
    });
  }

  void _changeBrightness(double value) async {
    setState(() => _brightness = value);
    try {
      await ScreenBrightness().setScreenBrightness(value);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const CircularProgressIndicator(color: Colors.white),
              const SizedBox(height: 16),
              Text('正在解压漫画包...', style: const TextStyle(color: Colors.white70)),
            ],
          ),
        ),
      );
    }

    if (_error != null) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, color: Colors.red, size: 60),
              const SizedBox(height: 16),
              Text(_error!, style: const TextStyle(color: Colors.white70)),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('返回', style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // 阅读区域：直接用字节渲染，不经过磁盘
          GestureDetector(
            onTap: _toggleUI,
            child: ScrollablePositionedList.builder(
              itemScrollController: _scrollController,
              itemPositionsListener: _positionsListener,
              itemCount: _pages.length,
              itemBuilder: (context, index) {
                return Image.memory(
                  _pages[index],
                  fit: BoxFit.fitWidth,
                  width: MediaQuery.of(context).size.width,
                  gaplessPlayback: true,
                  errorBuilder: (_, __, ___) => Container(
                    height: 200,
                    color: Colors.grey[900],
                    child: const Center(
                      child: Icon(Icons.broken_image, color: Colors.white38),
                    ),
                  ),
                );
              },
            ),
          ),

          // 顶部栏
          AnimatedPositioned(
            duration: const Duration(milliseconds: 250),
            top: _showUI ? 0 : -120,
            left: 0,
            right: 0,
            child: _buildTopBar(),
          ),

          // 底部栏
          AnimatedPositioned(
            duration: const Duration(milliseconds: 250),
            bottom: _showUI ? 0 : -180,
            left: 0,
            right: 0,
            child: _buildBottomBar(),
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar() {
    return Container(
      padding: EdgeInsets.only(
        top: MediaQuery.of(context).padding.top + 8,
        bottom: 12,
        left: 8,
        right: 16,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.black.withOpacity(0.85), Colors.transparent],
        ),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(
              Icons.arrow_back_ios_new,
              color: Colors.white,
              size: 20,
            ),
            onPressed: () => Navigator.pop(context),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  p.basenameWithoutExtension(widget.zipPath),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
                Text(
                  'ZIP 漫画包',
                  style: const TextStyle(color: Colors.white54, fontSize: 11),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.15),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _getBatteryIcon(_batteryLevel),
                  color: Colors.white,
                  size: 12,
                ),
                const SizedBox(width: 4),
                Text(
                  '$_batteryLevel%',
                  style: const TextStyle(color: Colors.white, fontSize: 10),
                ),
                const SizedBox(width: 6),
                const Text(
                  '|',
                  style: TextStyle(color: Colors.white24, fontSize: 10),
                ),
                const SizedBox(width: 6),
                Text(
                  _currentTime,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomBar() {
    if (_pages.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.9),
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(24),
          topRight: Radius.circular(24),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '第 ${_currentPageIndex + 1} / ${_pages.length} 页',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                '${((_currentPageIndex + 1) / _pages.length * 100).toStringAsFixed(1)}%',
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 4),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              activeTrackColor: Theme.of(context).colorScheme.primary,
            ),
            child: Slider(
              value: _currentPageIndex.toDouble().clamp(
                0,
                (_pages.length - 1).toDouble(),
              ),
              min: 0,
              max: (_pages.length - 1).toDouble(),
              onChanged: (val) {
                final idx = val.toInt();
                setState(() => _currentPageIndex = idx);
                if (_scrollController.isAttached) {
                  _scrollController.jumpTo(index: idx);
                }
              },
            ),
          ),
          Row(
            children: [
              const Icon(Icons.sunny, color: Colors.white54, size: 14),
              Expanded(
                child: Slider(value: _brightness, onChanged: _changeBrightness),
              ),
              const Icon(Icons.sunny, color: Colors.white, size: 18),
            ],
          ),
        ],
      ),
    );
  }

  IconData _getBatteryIcon(int level) {
    if (level > 85) return Icons.battery_full;
    if (level > 15) return Icons.battery_std;
    return Icons.battery_alert;
  }
}
