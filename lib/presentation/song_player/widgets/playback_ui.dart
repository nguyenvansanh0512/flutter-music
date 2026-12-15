import 'package:spotify/domain/listening/listening_tracker.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:spotify/shared/widgets/music_ui.dart';
import 'package:spotify/presentation/shell/application_frame.dart';
import 'premium_controls.dart';
import 'package:spotify/presentation/library/library_pages.dart';
import 'package:spotify/presentation/library/library_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:spotify/core/ai/ai_music_service.dart';
import 'package:spotify/presentation/ai/ai_dj_widgets.dart';
import 'package:spotify/service_locator.dart';
import '../bloc/song_player_cubit.dart';
import '../bloc/song_player_state.dart';
import '../pages/song_player.dart';

final playbackNavigatorKey = GlobalKey<NavigatorState>();
final playbackRouteObserver = RouteObserver<PageRoute<dynamic>>();
final fullPlayerVisible = ValueNotifier(false);
void markFullPlayer(bool visible) {
  scheduleMicrotask(() => fullPlayerVisible.value = visible);
}

class PlaybackShell extends StatefulWidget {
  final Widget child;
  const PlaybackShell({super.key, required this.child});
  @override
  State<PlaybackShell> createState() => _PlaybackShellState();
}

class _PlaybackShellState extends State<PlaybackShell>
    with WidgetsBindingObserver {
  late final OverlayEntry shellEntry;
  @override
  void didUpdateWidget(covariant PlaybackShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    shellEntry.markNeedsBuild();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    shellEntry = OverlayEntry(builder: _frame);
    if (sl.isRegistered<SongPlayerCubit>()) {
      AiRadioDjController.instance.attach(sl<SongPlayerCubit>());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) sl<SongPlayerCubit>().checkSleep();
    if ((state == AppLifecycleState.inactive ||
            state == AppLifecycleState.paused) &&
        sl.isRegistered<ListeningTracker>()) {
      sl<ListeningTracker>().checkpointNow();
    }
  }

  @override
  void dispose() {
    shellEntry.remove();
    shellEntry.dispose();
    WidgetsBinding.instance.removeObserver(this);
    if (sl.isRegistered<SongPlayerCubit>()) {
      unawaited(sl<SongPlayerCubit>().resetSession());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Overlay(initialEntries: [shellEntry]);
  Widget _frame(BuildContext context) => ValueListenableBuilder<bool>(
      valueListenable: fullPlayerVisible,
      child: widget.child,
      builder: (context, visible, navigator) => ApplicationFrame(
          fullPlayer: visible,
          player: visible || MediaQuery.of(context).viewInsets.bottom > 0
              ? const SizedBox.shrink()
              : MiniPlayer(
                  cubit: sl<SongPlayerCubit>(),
                  onOpen: () {
                    final song = sl<SongPlayerCubit>().currentSong;
                    if (song != null) {
                      playbackNavigatorKey.currentState?.push(MaterialPageRoute(
                          builder: (_) => SongPlayerPage(
                              songEntity: song, resumeOnly: true)));
                    }
                  }),
          child: navigator!));
}

class PlaybackCover extends StatelessWidget {
  final SongEntity song;
  final double size;
  const PlaybackCover({super.key, required this.song, this.size = 48});
  @override
  Widget build(BuildContext context) =>
      MusicArtwork(url: song.coverUrl, seed: song.title, size: size);
}

class MiniPlayer extends StatelessWidget {
  final SongPlayerCubit cubit;
  final VoidCallback onOpen;
  const MiniPlayer({super.key, required this.cubit, required this.onOpen});
  @override
  Widget build(BuildContext context) {
    if (MediaQuery.sizeOf(context).width >= 1200) {
      return DesktopPlayer(cubit: cubit, onOpen: onOpen);
    }
    return BlocBuilder<SongPlayerCubit, SongPlayerState>(
        bloc: cubit,
        builder: (context, state) {
          if (state is! SongPlayerLoaded || state.song == null) {
            return const SizedBox.shrink();
          }
          final s = state;
          return Material(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    child: Row(children: [
                      Expanded(
                          child: InkWell(
                              key: const Key('mini-open'),
                              onTap: onOpen,
                              child: Row(children: [
                                MusicArtwork(
                                    url: s.song!.coverUrl,
                                    seed: s.song!.title,
                                    size: 44),
                                const SizedBox(width: 12),
                                Expanded(
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                      Text(s.song!.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600)),
                                      const SizedBox(height: 3),
                                      Text(s.error ?? s.song!.artist,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall),
                                    ]))
                              ]))),
                      const AiRadioDjButton(),
                      if (s.isLoading)
                        const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(strokeWidth: 2))
                      else
                        MusicIconButton(
                            label: s.error != null
                                ? 'Retry playback'
                                : s.isPlaying
                                    ? 'Pause'
                                    : 'Play',
                            icon: s.error != null
                                ? Icons.refresh
                                : s.isPlaying
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                            onPressed: s.error != null
                                ? cubit.retry
                                : cubit.playOrPauseSong),
                      MusicIconButton(
                          label: 'Next',
                          icon: Icons.skip_next_rounded,
                          onPressed: cubit.next),
                    ])),
                LinearProgressIndicator(
                    minHeight: 2,
                    value: s.duration.inMilliseconds > 0
                        ? (s.position.inMilliseconds /
                                s.duration.inMilliseconds)
                            .clamp(0.0, 1.0)
                        : 0),
              ]));
        });
  }
}

String sleepLabel(SongPlayerLoaded s) => s.sleepAtEnd
    ? 'Sleep: end of track'
    : s.sleepDeadline == null
        ? 'Sleep timer'
        : 'Sleep until ${s.sleepDeadline!.hour.toString().padLeft(2, '0')}:${s.sleepDeadline!.minute.toString().padLeft(2, '0')}';
void showSleepTimer(BuildContext context, SongPlayerCubit cubit) {
  showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
              child: SingleChildScrollView(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(
                leading: const Icon(Icons.bedtime_outlined),
                title: const Text('Sleep timer'),
                subtitle: Text(cubit.state is SongPlayerLoaded
                    ? sleepLabel(cubit.state as SongPlayerLoaded)
                    : 'Choose when the music rests.')),
            for (final minutes in [5, 10, 15, 30, 60])
              ListTile(
                  title: Text('$minutes minutes'),
                  onTap: () {
                    cubit.setSleep(Duration(minutes: minutes));
                    Navigator.pop(sheet);
                  }),
            ListTile(
                selected: cubit.state is SongPlayerLoaded &&
                    (cubit.state as SongPlayerLoaded).sleepAtEnd,
                trailing: cubit.state is SongPlayerLoaded &&
                        (cubit.state as SongPlayerLoaded).sleepAtEnd
                    ? const Icon(Icons.check)
                    : null,
                title: const Text('End of current track'),
                onTap: () {
                  cubit.sleepAtTrackEnd();
                  Navigator.pop(sheet);
                }),
            ListTile(
                title: const Text('Cancel timer'),
                onTap: () {
                  cubit.cancelSleep();
                  Navigator.pop(sheet);
                }),
          ]))));
}

void showPlaybackQueue(BuildContext context, SongPlayerCubit cubit) {
  Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => PlaybackQueuePage(cubit: cubit)));
}

class PlaybackQueuePage extends StatelessWidget {
  final SongPlayerCubit cubit;
  const PlaybackQueuePage({super.key, required this.cubit});
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Playback queue')),
      body: QueueContents(cubit: cubit));
}

class QueueContents extends StatelessWidget {
  final SongPlayerCubit cubit;
  const QueueContents({super.key, required this.cubit});
  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 12, 12),
            child: Row(children: [
              Expanded(
                  child: Text('Your queue',
                      style: Theme.of(context).textTheme.titleLarge)),
              MusicIconButton(
                  label: 'Clear upcoming',
                  icon: Icons.playlist_remove_rounded,
                  onPressed: cubit.clearUpcoming)
            ])),
        Expanded(
            child: BlocBuilder<SongPlayerCubit, SongPlayerState>(
                bloc: cubit,
                buildWhen: (a, b) =>
                    a is! SongPlayerLoaded ||
                    b is! SongPlayerLoaded ||
                    a.queueIndex != b.queueIndex ||
                    a.queue.map((e) => e.id).join() !=
                        b.queue.map((e) => e.id).join() ||
                    a.isPlaying != b.isPlaying,
                builder: (context, state) {
                  if (state is! SongPlayerLoaded || state.queue.isEmpty) {
                    return const MusicEmptyState(
                        title: 'The stage is yours.',
                        message: 'Add a track to start building your queue.',
                        icon: Icons.queue_music_rounded);
                  }
                  return ReorderableListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      buildDefaultDragHandles: false,
                      itemCount: state.queue.length,
                      onReorderItem: (oldIndex, newIndex) => cubit.reorder(
                          oldIndex,
                          newIndex > oldIndex ? newIndex + 1 : newIndex),
                      itemBuilder: (context, index) {
                        final entry = state.queue[index];
                        final current = index == state.queueIndex;
                        return Column(
                            key: ValueKey(entry.id),
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (current || index == state.queueIndex + 1)
                                Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                        12, 20, 12, 10),
                                    child: Text(
                                        current ? 'NOW PLAYING' : 'UP NEXT',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                                letterSpacing: 1.8,
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .primary))),
                              ListTile(
                                  selected: current,
                                  selectedTileColor: Theme.of(context)
                                      .colorScheme
                                      .primary
                                      .withValues(alpha: .08),
                                  leading: MusicArtwork(
                                      url: entry.song.coverUrl,
                                      seed: entry.song.title,
                                      size: 40),
                                  title: Text(entry.song.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis),
                                  subtitle: Text(entry.song.artist,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis),
                                  onTap: () => cubit.selectEntry(entry.id),
                                  trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (current && state.isPlaying)
                                          Icon(Icons.graphic_eq_rounded,
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .primary,
                                              size: 18),
                                        MusicIconButton(
                                            label: 'Remove from queue',
                                            icon: Icons.close_rounded,
                                            onPressed: () =>
                                                cubit.removeEntry(entry.id)),
                                        ReorderableDragStartListener(
                                            index: index,
                                            child: const Padding(
                                                padding: EdgeInsets.all(12),
                                                child: Icon(
                                                    Icons.drag_handle_rounded,
                                                    size: 18))),
                                      ])),
                            ]);
                      });
                })),
      ]);
}

class SongQueueMenu extends StatelessWidget {
  final SongEntity song;
  final List<SongEntity>? contextQueue;
  const SongQueueMenu({super.key, required this.song, this.contextQueue});
  @override
  Widget build(BuildContext context) {
    if (!sl.isRegistered<SongPlayerCubit>()) return const SizedBox.shrink();
    final cubit = sl<SongPlayerCubit>();
    return PopupMenuButton<String>(
        tooltip: 'Queue actions',
        icon: const Icon(Icons.more_vert),
        onSelected: (action) {
          switch (action) {
            case 'now':
              cubit.selectSong(song,
                  contextQueue: contextQueue, autoPlay: true);
              break;
            case 'next':
              cubit.addToQueue(song, next: true);
              break;
            case 'add':
              cubit.addToQueue(song);
              break;
            case 'queue':
              showPlaybackQueue(context, cubit);
              break;
            case 'playlist':
              showAddToPlaylist(context, song);
              break;
          }
        },
        itemBuilder: (_) => [
              PopupMenuItem(value: 'now', child: Text('Play now')),
              PopupMenuItem(value: 'next', child: Text('Play next')),
              PopupMenuItem(value: 'add', child: Text('Add to queue')),
              const PopupMenuItem(value: 'queue', child: Text('View queue')),
              if (sl.isRegistered<LibraryCubit>())
                const PopupMenuItem(
                    value: 'playlist', child: Text('Add to playlist')),
            ]);
  }
}
