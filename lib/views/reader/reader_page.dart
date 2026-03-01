import 'dart:async';
import 'dart:io' as io;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:battery_plus/battery_plus.dart';
import 'package:intl/intl.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'package:path/path.dart' as p;
import 'package:extended_image/extended_image.dart';
import '../../providers/comic_provider.dart';
import '../../providers/theme_provider.dart';
import '../../models/comic.dart';

class ReaderPage extends StatefulWidget {
  final Comic comic;
  final List<Chapter> chapters;
  final Chapter initialChapter;

  const ReaderPage({
    super.key,
    required this.comic,
    required this.chapters,
    required this.initialChapter,
  });

  @override
  State<ReaderPage> createState() => _ReaderPageState();
}

class _ReaderPageState extends State<ReaderPage> {
  late Chapter currentChapter;
  late int currentChapterIndex;

  final ItemScrollController _itemScrollController = ItemScrollController();
  final ItemPositionsListener _itemPositionsListener =
      ItemPositionsListener.create();

  final Battery _battery = Battery();

  bool _showUI = true;
  double _brightness = 0.5;
  int _currentPageIndex = 0;
  int _batteryLevel = 100;
  late Timer _clockTimer;
  String _currentTime = "";

  Timer? _uiTimer;
  bool _isJumping = false;

  @override
  void initState() {
    super.initState();
    currentChapter = widget.initialChapter;
    currentChapterIndex = widget.chapters.indexOf(currentChapter);
    _currentPageIndex = widget.comic.lastReadPageIndex;

    _initBrightness();
    _initBattery();
    _startClock();
    _hideUIAfterDelay();

    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_currentPageIndex > 0 && _itemScrollController.isAttached) {
        _itemScrollController.jumpTo(index: _currentPageIndex);
      }
    });

    _itemPositionsListener.itemPositions.addListener(() {
      final positions = _itemPositionsListener.itemPositions.value;
      if (positions.isNotEmpty && !_isJumping) {
        try {
          final topItem = positions.reduce(
            (min, p) =>
                p.itemLeadingEdge.abs() < min.itemLeadingEdge.abs() ? p : min,
          );
          if (_currentPageIndex != topItem.index) {
            if (mounted) {
              setState(() => _currentPageIndex = topItem.index);
              _saveProgress();
            }
          }
        } catch (e) {
          // Ignore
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

  void _initBrightness() async {
    try {
      _brightness = await ScreenBrightness().current;
      if (mounted) setState(() {});
    } catch (e) {
      debugPrint('Error getting brightness: $e');
    }
  }

  void _initBattery() async {
    try {
      final level = await _battery.batteryLevel;
      if (mounted) setState(() => _batteryLevel = level);
      _battery.onBatteryStateChanged.listen((_) async {
        final level = await _battery.batteryLevel;
        if (mounted) setState(() => _batteryLevel = level);
      });
    } catch (e) {
      debugPrint('Error getting battery: $e');
    }
  }

  void _startClock() {
    _currentTime = DateFormat('HH:mm').format(DateTime.now());
    _clockTimer = Timer.periodic(const Duration(minutes: 1), (timer) {
      if (mounted) {
        setState(() {
          _currentTime = DateFormat('HH:mm').format(DateTime.now());
        });
      }
    });
  }

  void _toggleUI() {
    setState(() {
      _showUI = !_showUI;
      if (_showUI) {
        _hideUIAfterDelay();
      }
    });
  }

  void _hideUIAfterDelay() {
    _uiTimer?.cancel();
    _uiTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && _showUI) {
        setState(() => _showUI = false);
      }
    });
  }

  void _changeBrightness(double value) async {
    setState(() => _brightness = value);
    try {
      await ScreenBrightness().setScreenBrightness(value);
    } catch (e) {
      debugPrint('Error setting brightness: $e');
    }
  }

  void _nextChapter() {
    if (currentChapterIndex < widget.chapters.length - 1) {
      setState(() {
        currentChapterIndex++;
        currentChapter = widget.chapters[currentChapterIndex];
        _currentPageIndex = 0;
        _isJumping = true;
      });
      if (_itemScrollController.isAttached) {
        _itemScrollController.jumpTo(index: 0);
      }
      _isJumping = false;
      _saveProgress();
    } else {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('已经是最后一章了')));
    }
  }

  void _previousChapter() {
    if (currentChapterIndex > 0) {
      setState(() {
        currentChapterIndex--;
        currentChapter = widget.chapters[currentChapterIndex];
        _currentPageIndex = 0;
        _isJumping = true;
      });
      if (_itemScrollController.isAttached) {
        _itemScrollController.jumpTo(index: 0);
      }
      _isJumping = false;
      _saveProgress();
    } else {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('已经是第一章了')));
    }
  }

  void _saveProgress() {
    context.read<ComicProvider>().updateProgress(
      widget.comic.id,
      currentChapter.id,
      _currentPageIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // Reader Content using extended_image
          GestureDetector(
            onTap: _toggleUI,
            child: ScrollablePositionedList.builder(
              itemScrollController: _itemScrollController,
              itemPositionsListener: _itemPositionsListener,
              itemCount: currentChapter.pagePaths.length,
              addRepaintBoundaries: true,
              addAutomaticKeepAlives: true,
              minCacheExtent: MediaQuery.of(context).size.height * 3,
              itemBuilder: (context, index) {
                return ExtendedImage.file(
                  io.File(currentChapter.pagePaths[index]),
                  fit: BoxFit.fitWidth,
                  width: MediaQuery.of(context).size.width,
                  mode: ExtendedImageMode.gesture,
                  initGestureConfigHandler: (state) {
                    return GestureConfig(
                      minScale: 1.0,
                      animationMinScale: 0.7,
                      maxScale: 4.0,
                      animationMaxScale: 4.5,
                      speed: 1.0,
                      inertialSpeed: 100.0,
                      initialScale: 1.0,
                      inPageView: false,
                      initialAlignment: InitialAlignment.topCenter,
                    );
                  },
                  // Load higher priority if nearby
                  enableLoadState: true,
                  loadStateChanged: (ExtendedImageState state) {
                    switch (state.extendedImageLoadState) {
                      case LoadState.loading:
                        return Container(
                          height: 300,
                          color: Colors.black,
                          alignment: Alignment.center,
                          child: const CircularProgressIndicator(
                            strokeWidth: 2,
                          ),
                        );
                      case LoadState.failed:
                        return GestureDetector(
                          onTap: () => state.reLoadImage(),
                          child: Container(
                            height: 300,
                            color: Colors.grey[900],
                            alignment: Alignment.center,
                            child: const Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.refresh,
                                  color: Colors.white54,
                                  size: 40,
                                ),
                                SizedBox(height: 8),
                                Text(
                                  '图片载入失败，点击重试',
                                  style: TextStyle(
                                    color: Colors.white38,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      case LoadState.completed:
                        return null; // Show completion (image)
                    }
                  },
                );
              },
            ),
          ),

          // Top Toolbar
          AnimatedPositioned(
            duration: const Duration(milliseconds: 250),
            top: _showUI ? 0 : -100,
            left: 0,
            right: 0,
            child: _buildTopBar(),
          ),

          // Bottom Toolbar
          AnimatedPositioned(
            duration: const Duration(milliseconds: 250),
            bottom: _showUI ? 0 : -220,
            left: 0,
            right: 0,
            child: _buildBottomBar(),
          ),

          // Side-triggers for chapters
          if (!_showUI)
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: 40,
              child: GestureDetector(
                key: const ValueKey('prev_chapter_area'),
                onHorizontalDragEnd: (d) {
                  if (d.primaryVelocity! > 600) _previousChapter();
                },
              ),
            ),
          if (!_showUI)
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              width: 40,
              child: GestureDetector(
                key: const ValueKey('next_chapter_area'),
                onHorizontalDragEnd: (d) {
                  if (d.primaryVelocity! < -600) _nextChapter();
                },
              ),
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
                  widget.comic.title,
                  maxLines: 1,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  currentChapter.title,
                  maxLines: 1,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 11,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _buildInfoPill(),
        ],
      ),
    );
  }

  Widget _buildInfoPill() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.15),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(_getBatteryIcon(_batteryLevel), color: Colors.white, size: 12),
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
    );
  }

  IconData _getBatteryIcon(int level) {
    if (level > 85) return Icons.battery_full;
    if (level > 15) return Icons.battery_std;
    return Icons.battery_alert;
  }

  Widget _buildBottomBar() {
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
                '第 ${_currentPageIndex + 1} / ${currentChapter.pagePaths.length} 页',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                '${((_currentPageIndex + 1) / currentChapter.pagePaths.length * 100).toStringAsFixed(1)}%',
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
                (currentChapter.pagePaths.length - 1).toDouble(),
              ),
              min: 0,
              max: (currentChapter.pagePaths.length - 1).toDouble(),
              onChanged: (val) {
                setState(() => _currentPageIndex = val.toInt());
                if (_itemScrollController.isAttached) {
                  _itemScrollController.jumpTo(index: _currentPageIndex);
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
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildControlBtn(
                Icons.skip_previous_rounded,
                '上一章',
                _previousChapter,
              ),
              _buildControlBtn(
                context.watch<ThemeProvider>().isDarkMode
                    ? Icons.wb_sunny_rounded
                    : Icons.nightlight_round,
                '模式',
                () => context.read<ThemeProvider>().toggleTheme(),
              ),
              _buildControlBtn(Icons.skip_next_rounded, '下一章', _nextChapter),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildControlBtn(IconData icon, String label, VoidCallback? onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          children: [
            Icon(icon, color: Colors.white, size: 24),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(color: Colors.white70, fontSize: 10),
            ),
          ],
        ),
      ),
    );
  }
}
