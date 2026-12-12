import 'package:flutter/rendering.dart';
import 'package:spotify/shared/widgets/music_ui.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:spotify/core/utils/lrc_parser.dart';

class LyricsDisplay extends StatefulWidget {
  final String lyricsUrl;
  final Duration currentPosition;

  const LyricsDisplay({
    super.key,
    required this.lyricsUrl,
    required this.currentPosition,
  });

  @override
  State<LyricsDisplay> createState() => _LyricsDisplayState();
}

class _LyricsDisplayState extends State<LyricsDisplay> {
  List<LrcLine> _lrcLines = [];
  bool _isLoading = true;
  String _error = '';
  final ScrollController _scrollController = ScrollController();
  int _currentIndex = -1;
  bool _following = true;

  // Chiều cao cố định cho mỗi dòng lyrics
  static const double _itemHeight = 60.0;

  @override
  void initState() {
    super.initState();
    _loadLyrics();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadLyrics() async {
    try {
      final response = await http
          .get(Uri.parse(widget.lyricsUrl))
          .timeout(const Duration(seconds: 15));
      if (!mounted) return;
      if (response.statusCode == 200) {
        // Explicitly decode as UTF-8 to handle Vietnamese characters
        final lrcContent = utf8.decode(response.bodyBytes);
        setState(() {
          _lrcLines = LrcParser.parse(lrcContent);
          _currentIndex =
              LrcParser.findCurrentLineIndex(_lrcLines, widget.currentPosition);
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = 'Failed to load lyrics';
          _isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Error: ${e.toString()}';
        _isLoading = false;
      });
    }
  }

  @override
  void didUpdateWidget(LyricsDisplay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentPosition != widget.currentPosition) {
      final newIndex =
          LrcParser.findCurrentLineIndex(_lrcLines, widget.currentPosition);

      if (newIndex != _currentIndex) {
        setState(() {
          _currentIndex = newIndex;
        });
        // Scroll ngay lập tức khi có dòng mới
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _following && newIndex >= 0) _scrollToCenter(newIndex);
        });
      }
    }
  }

  void _scrollToCenter(int index) {
    if (!_scrollController.hasClients || _lrcLines.isEmpty) return;

    // Tính offset để dòng hiện tại nằm chính giữa màn hình
    final targetOffset = index * _itemHeight;

    // Clamp để đảm bảo không scroll quá giới hạn
    final clampedOffset = targetOffset.clamp(
      _scrollController.position.minScrollExtent,
      _scrollController.position.maxScrollExtent,
    );

    _scrollController.animateTo(
      clampedOffset,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 400),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    if (_error.isNotEmpty) {
      return Center(
        child: Text(
          _error,
          style: const TextStyle(color: Colors.red),
        ),
      );
    }

    if (_lrcLines.isEmpty) {
      return const Center(
        child: Text(
          'No lyrics available',
          style: TextStyle(color: Colors.grey),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        // Padding để có thể scroll dòng đầu/cuối vào giữa
        final verticalPadding = ((constraints.maxHeight - _itemHeight) / 2)
            .clamp(0.0, double.infinity);

        return Stack(children: [
          NotificationListener<UserScrollNotification>(
              onNotification: (n) {
                if (n.direction != ScrollDirection.idle && _following) {
                  setState(() => _following = false);
                }
                return false;
              },
              child: ListView.builder(
                controller: _scrollController,
                itemCount: _lrcLines.length,
                padding: EdgeInsets.symmetric(
                  vertical: verticalPadding,
                  horizontal: 16,
                ),
                itemBuilder: (context, index) {
                  final isActive = index == _currentIndex;
                  final distance = (index - _currentIndex).abs();
                  final opacity = isActive
                      ? 1.0
                      : (1.0 - (distance * 0.18)).clamp(0.25, 0.6);

                  return SizedBox(
                    height: _itemHeight,
                    child: Center(
                      child: AnimatedDefaultTextStyle(
                        duration: Ui.motion(context),
                        style: TextStyle(
                          fontFamily: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.fontFamily,
                          fontSize: isActive ? 24 : 18,
                          fontWeight:
                              isActive ? FontWeight.bold : FontWeight.normal,
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: opacity.clamp(.55, 1.0)),
                          height: 1.4,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Text(
                            _lrcLines[index].lyrics,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              )),
          if (!_following)
            Positioned(
                right: 16,
                bottom: 16,
                child: MusicButton(
                    label: 'Follow lyrics',
                    icon: Icons.my_location,
                    onPressed: () {
                      setState(() => _following = true);
                      _scrollToCenter(_currentIndex < 0 ? 0 : _currentIndex);
                    }))
        ]);
      },
    );
  }
}
