import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:spotify/core/ai/ai_music_service.dart';
import 'package:spotify/domain/entities/catalog.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:spotify/domain/repositories/catalog_repository.dart';
import 'package:spotify/presentation/song_player/bloc/song_player_cubit.dart';
import 'package:spotify/presentation/song_player/bloc/song_player_state.dart';
import 'package:spotify/presentation/song_player/pages/song_player.dart';
import 'package:spotify/presentation/song_player/widgets/premium_controls.dart';
import 'package:spotify/service_locator.dart';
import 'package:spotify/shared/widgets/favorite_button.dart';
import 'package:spotify/shared/widgets/music_ui.dart';

/// TikTok-style vertical music reels that use AI chorus analysis to jump
/// directly to the chorus/drop of each song.
class AiChorusReelsPage extends StatefulWidget {
  const AiChorusReelsPage({super.key});

  @override
  State<AiChorusReelsPage> createState() => _AiChorusReelsPageState();
}

class _AiChorusReelsPageState extends State<AiChorusReelsPage> {
  final PageController _pageController = PageController();
  List<SongEntity> _songs = const [];
  bool _loading = true;
  String? _error;
  int _activeIndex = 0;
  String? _pendingSeekKey;
  Duration? _pendingSeekTarget;
  String? _lastSyncedSongKey;
  bool _programmaticPageChange = false;
  StreamSubscription<SongPlayerState>? _sub;

  @override
  void initState() {
    super.initState();
    if (sl.isRegistered<SongPlayerCubit>()) {
      _sub = sl<SongPlayerCubit>().stream.listen(_onPlayerUpdate);
    }
    unawaited(_loadTracks());
  }

  @override
  void dispose() {
    _sub?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _loadTracks() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    if (!sl.isRegistered<CatalogRepository>()) {
      setState(() {
        _loading = false;
        _error = 'Catalog repository is unavailable.';
      });
      return;
    }
    final repo = sl<CatalogRepository>();
    final results = await Future.wait([
      repo.load(const CatalogQuery(
          source: SongSource.supabase, kind: CatalogKind.songs)),
      repo.load(const CatalogQuery(
          source: SongSource.jamendo, kind: CatalogKind.songs, mode: 'popular')),
    ]);

    final combined = <SongEntity>[];
    String? err;
    for (final res in results) {
      res.fold(
        (l) => err ??= l,
        (page) => combined.addAll(page.songs.where((s) => s.available)),
      );
    }

    if (!mounted) return;
    setState(() {
      _loading = false;
      _songs = combined;
      _error = combined.isEmpty ? (err ?? 'Chưa có bài hát nào để phát.') : null;
    });

    if (combined.isNotEmpty) {
      unawaited(_playChorusAt(0));
    }
  }

  Future<void> _playChorusAt(int index) async {
    if (index < 0 || index >= _songs.length) return;
    if (!sl.isRegistered<SongPlayerCubit>()) return;
    final song = _songs[index];
    final analysis = AiRadioDjController.analyzeChorus(song);
    _lastSyncedSongKey = song.identity.key;
    _pendingSeekKey = song.identity.key;
    _pendingSeekTarget = analysis.startAt;

    final cubit = sl<SongPlayerCubit>();
    await cubit.selectSong(song, contextQueue: _songs, autoPlay: true);
  }

  void _onPlayerUpdate(SongPlayerState state) {
    if (state is! SongPlayerLoaded) return;
    final song = state.song;
    if (song == null) return;

    // Sync PageView + chorus seek when user presses Next/Prev (▶| / |◀) in bottom player
    final key = song.identity.key;
    if (key != _lastSyncedSongKey) {
      final idx = _songs.indexWhere((s) => s.identity.key == key);
      if (idx >= 0) {
        _lastSyncedSongKey = key;
        final analysis = AiRadioDjController.analyzeChorus(song);
        _pendingSeekKey = key;
        _pendingSeekTarget = analysis.startAt;
        if (idx != _activeIndex && _pageController.hasClients) {
          _programmaticPageChange = true;
          if (mounted) setState(() => _activeIndex = idx);
          unawaited(_pageController
              .animateToPage(
                idx,
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOut,
              )
              .whenComplete(() => _programmaticPageChange = false));
        }
      }
    }

    final target = _pendingSeekTarget;
    if (target == null) return;
    if (key != _pendingSeekKey) return;
    if (state.isLoading || state.duration <= Duration.zero) return;

    _pendingSeekKey = null;
    _pendingSeekTarget = null;
    final clamped = target < state.duration - const Duration(seconds: 5)
        ? target
        : Duration(seconds: (state.duration.inSeconds * 0.3).round());
    if (clamped > Duration.zero) {
      unawaited(sl<SongPlayerCubit>().seekToPosition(clamped));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.auto_awesome_rounded, size: 20),
            SizedBox(width: 8),
            Text('AI Chorus Reels'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Tải lại danh sách',
            onPressed: _loadTracks,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _songs.isEmpty
              ? MusicEmptyState(
                  title: 'Không tải được AI Chorus Reels',
                  message: _error!,
                  icon: Icons.music_off_rounded,
                  action: 'Thử lại',
                  onAction: _loadTracks,
                )
              : Stack(
                  children: [
                    PageView.builder(
                      controller: _pageController,
                      scrollDirection: Axis.vertical,
                      itemCount: _songs.length,
                      onPageChanged: (index) {
                        setState(() => _activeIndex = index);
                        if (!_programmaticPageChange) {
                          unawaited(_playChorusAt(index));
                        }
                      },
                      itemBuilder: (context, index) => _ReelCard(
                        song: _songs[index],
                        analysis:
                            AiRadioDjController.analyzeChorus(_songs[index]),
                        onReplayChorus: () => _playChorusAt(index),
                        onOpenFull: () async {
                          final song = _songs[index];
                          if (sl.isRegistered<SongPlayerCubit>()) {
                            final cubit = sl<SongPlayerCubit>();
                            await cubit.seekToPosition(Duration.zero);
                            if (!cubit.isPlaying) {
                              cubit.playOrPauseSong();
                            }
                          }
                          if (!context.mounted) return;
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => SongPlayerPage(
                                songEntity: song,
                                queue: _songs,
                                resumeOnly: true,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    // Quick up/down navigation buttons for desktop/mouse users
                    Positioned(
                      right: 16,
                      top: 16,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: c.surface.withValues(alpha: 0.85),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                              color: c.outlineVariant.withValues(alpha: 0.6)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${_activeIndex + 1}/${_songs.length}',
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                            const SizedBox(width: 4),
                            IconButton(
                              tooltip: 'Bài trước',
                              visualDensity: VisualDensity.compact,
                              iconSize: 18,
                              onPressed: _activeIndex > 0
                                  ? () => _pageController.previousPage(
                                        duration:
                                            const Duration(milliseconds: 300),
                                        curve: Curves.easeOut,
                                      )
                                  : null,
                              icon: const Icon(Icons.keyboard_arrow_up_rounded),
                            ),
                            IconButton(
                              tooltip: 'Bài tiếp theo',
                              visualDensity: VisualDensity.compact,
                              iconSize: 18,
                              onPressed: _activeIndex < _songs.length - 1
                                  ? () => _pageController.nextPage(
                                        duration:
                                            const Duration(milliseconds: 300),
                                        curve: Curves.easeOut,
                                      )
                                  : null,
                              icon:
                                  const Icon(Icons.keyboard_arrow_down_rounded),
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

class _ReelCard extends StatelessWidget {
  final SongEntity song;
  final ChorusAnalysis analysis;
  final VoidCallback onReplayChorus;
  final VoidCallback onOpenFull;

  const _ReelCard({
    required this.song,
    required this.analysis,
    required this.onReplayChorus,
    required this.onOpenFull,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final cubit = sl.isRegistered<SongPlayerCubit>()
        ? sl<SongPlayerCubit>()
        : null;

    final compactHeight = MediaQuery.sizeOf(context).height < 760;
    return Container(
      padding: EdgeInsets.symmetric(
          horizontal: 24, vertical: compactHeight ? 12 : 20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            c.primaryContainer.withValues(alpha: 0.35),
            Theme.of(context).scaffoldBackgroundColor,
          ],
        ),
      ),
      child: Center(
        child: SingleChildScrollView(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
              // AI Chorus badge
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: c.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: c.primary.withValues(alpha: 0.35)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.auto_awesome_rounded,
                        size: 16, color: c.primary),
                    const SizedBox(width: 6),
                    Text(
                      '${analysis.highlightLabel} • ${musicTime(analysis.startAt)} • ~${analysis.estimatedBpm} BPM',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            color: c.primary,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: compactHeight ? 14 : 20),
              // Cover art + tap to play/pause
              GestureDetector(
                onTap: cubit?.playOrPauseSong,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    MusicArtwork(
                      url: song.coverUrl,
                      seed: song.title,
                      size: compactHeight ? 190 : 220,
                    ),
                    if (cubit != null)
                      BlocBuilder<SongPlayerCubit, SongPlayerState>(
                        bloc: cubit,
                        builder: (context, state) {
                          final playing = state is SongPlayerLoaded &&
                              state.song?.identity.key == song.identity.key &&
                              state.isPlaying;
                          final loading = state is SongPlayerLoaded &&
                              state.song?.identity.key == song.identity.key &&
                              state.isLoading;
                          if (loading) {
                            return Container(
                              width: 58,
                              height: 58,
                              decoration: BoxDecoration(
                                color: c.surface.withValues(alpha: 0.8),
                                shape: BoxShape.circle,
                              ),
                              child: const Padding(
                                padding: EdgeInsets.all(16),
                                child:
                                    CircularProgressIndicator(strokeWidth: 2.5),
                              ),
                            );
                          }
                          return Container(
                            width: 58,
                            height: 58,
                            decoration: BoxDecoration(
                              color: c.surface.withValues(alpha: 0.78),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              playing
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              size: 34,
                              color: c.primary,
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Text(
                song.title,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 6),
              Text(
                song.artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: c.onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: 16),
              if (cubit != null) PlaybackProgress(cubit: cubit, inline: true),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  FavoriteButton(songEntity: song),
                  OutlinedButton.icon(
                    onPressed: onReplayChorus,
                    icon: const Icon(Icons.replay_rounded, size: 18),
                    label: const Text('Nghe lại điệp khúc'),
                  ),
                  FilledButton.icon(
                    onPressed: onOpenFull,
                    icon: const Icon(Icons.open_in_full_rounded, size: 18),
                    label: const Text('Nghe Full bài'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'Vuốt lên/xuống hoặc bấm ⏮ ⏭ ở thanh phát nhạc để chuyển bài',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: c.onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
      ),
    ),
    );
  }
}
