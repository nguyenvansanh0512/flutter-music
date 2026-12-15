import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:spotify/shared/widgets/music_ui.dart';
import 'package:spotify/shared/bloc/favorites/favorites_cubit.dart';
import 'package:spotify/presentation/ai/ai_dj_widgets.dart';
import 'package:spotify/service_locator.dart';
import '../bloc/song_player_cubit.dart';
import '../bloc/song_player_state.dart';
import 'playback_ui.dart';

String musicTime(Duration value) =>
    '${value.inMinutes.toString().padLeft(2, '0')}:${(value.inSeconds % 60).toString().padLeft(2, '0')}';
BuildContext playerOverlay(BuildContext fallback) =>
    playbackNavigatorKey.currentState?.overlay?.context ?? fallback;

class PlaybackProgress extends StatelessWidget {
  final SongPlayerCubit cubit;
  final bool inline;
  const PlaybackProgress({super.key, required this.cubit, this.inline = false});
  @override
  Widget build(BuildContext context) =>
      BlocBuilder<SongPlayerCubit, SongPlayerState>(
          bloc: cubit,
          builder: (context, state) {
            final s = state is SongPlayerLoaded ? state : null;
            final max =
                math.max(1.0, s?.duration.inMilliseconds.toDouble() ?? 1);
            final slider = Slider(
                value:
                    (s?.position.inMilliseconds.toDouble() ?? 0).clamp(0, max),
                max: max,
                semanticFormatterCallback: (v) =>
                    musicTime(Duration(milliseconds: v.round())),
                onChanged: s == null ||
                        s.isLoading ||
                        s.duration == Duration.zero
                    ? null
                    : (value) => cubit
                        .seekToPosition(Duration(milliseconds: value.round())));
            final style = Theme.of(context).textTheme.bodySmall?.copyWith(
                fontSize: 10,
                fontFeatures: const [FontFeature.tabularFigures()]);
            if (inline) {
              return Row(children: [
                Text(musicTime(s?.position ?? Duration.zero), style: style),
                Expanded(child: slider),
                Text(musicTime(s?.duration ?? Duration.zero), style: style)
              ]);
            }
            return Column(children: [
              slider,
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text(musicTime(s?.position ?? Duration.zero), style: style),
                Text(musicTime(s?.duration ?? Duration.zero), style: style)
              ])
            ]);
          });
}

class PlaybackButtons extends StatelessWidget {
  final SongPlayerCubit cubit;
  final bool large;
  const PlaybackButtons({super.key, required this.cubit, this.large = false});
  @override
  Widget build(BuildContext context) => BlocBuilder<SongPlayerCubit,
          SongPlayerState>(
      bloc: cubit,
      buildWhen: (a, b) =>
          a is! SongPlayerLoaded ||
          b is! SongPlayerLoaded ||
          a.isPlaying != b.isPlaying ||
          a.isBuffering != b.isBuffering ||
          a.isLoading != b.isLoading ||
          a.error != b.error ||
          a.shuffle != b.shuffle ||
          a.repeat != b.repeat ||
          a.song != b.song,
      builder: (context, state) {
        final s = state is SongPlayerLoaded ? state : null;
        final ready = s?.song != null;
        return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          MusicIconButton(
              label: 'Shuffle',
              icon: Icons.shuffle_rounded,
              selected: s?.shuffle == true,
              onPressed: ready ? () => cubit.setShuffle(!s!.shuffle) : null),
          MusicIconButton(
              label: 'Previous',
              icon: Icons.skip_previous_rounded,
              onPressed: ready ? cubit.previous : null),
          Padding(
              padding: EdgeInsets.symmetric(horizontal: large ? 8 : 0),
              child: SizedBox(
                  width: large ? 64 : 44,
                  height: large ? 64 : 44,
                  child: Semantics(
                      label: s?.isPlaying == true ? 'Pause' : 'Play',
                      button: true,
                      child: FilledButton(
                          style: FilledButton.styleFrom(
                              shape: const CircleBorder(),
                              padding: EdgeInsets.zero),
                          onPressed: !ready || s!.isLoading
                              ? null
                              : s.error != null
                                  ? cubit.retry
                                  : cubit.playOrPauseSong,
                          child: s?.isLoading == true || s?.isBuffering == true
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2))
                              : Icon(
                                  s?.error != null
                                      ? Icons.refresh_rounded
                                      : s?.isPlaying == true
                                          ? Icons.pause_rounded
                                          : Icons.play_arrow_rounded,
                                  size: large ? 32 : 25))))),
          MusicIconButton(
              label: 'Next',
              icon: Icons.skip_next_rounded,
              onPressed: ready ? cubit.next : null),
          MusicIconButton(
              label: 'Repeat: ${s?.repeat.name ?? 'off'}',
              icon: s?.repeat == PlaybackRepeat.one
                  ? Icons.repeat_one_rounded
                  : Icons.repeat_rounded,
              selected: s != null && s.repeat != PlaybackRepeat.off,
              onPressed: ready
                  ? () => cubit.setRepeat(
                      PlaybackRepeat.values[(s!.repeat.index + 1) % 3])
                  : null),
        ]);
      });
}

class PlayerExtras extends StatelessWidget {
  final SongPlayerCubit cubit;
  final VoidCallback? onLyrics;
  const PlayerExtras({super.key, required this.cubit, this.onLyrics});
  @override
  Widget build(BuildContext context) =>
      Wrap(alignment: WrapAlignment.center, spacing: 8, children: [
        MusicIconButton(
            label: 'Back 10 seconds',
            icon: Icons.replay_10_rounded,
            onPressed: cubit.skipBackward),
        MusicIconButton(
            label: 'Forward 10 seconds',
            icon: Icons.forward_10_rounded,
            onPressed: cubit.skipForward),
        MusicIconButton(
            label: 'Playback queue',
            icon: Icons.queue_music_rounded,
            onPressed: () => showPlaybackQueue(playerOverlay(context), cubit)),
        if (onLyrics != null)
          MusicIconButton(
              label: 'Lyrics',
              icon: Icons.lyrics_outlined,
              onPressed: onLyrics),
        MusicIconButton(
            label: 'Sleep timer',
            icon: Icons.bedtime_outlined,
            onPressed: () => showSleepTimer(playerOverlay(context), cubit)),
        MusicIconButton(
            label: 'Stop', icon: Icons.stop_rounded, onPressed: cubit.stopSong),
        PopupMenuButton<double>(
            tooltip: 'Playback speed',
            icon: const Icon(Icons.speed_rounded),
            onSelected: cubit.setSpeed,
            itemBuilder: (_) => [
                  for (final speed in [.5, .75, 1.0, 1.25, 1.5, 2.0])
                    PopupMenuItem(value: speed, child: Text('${speed}x'))
                ]),
        MusicIconButton(
            label: 'Volume',
            icon: Icons.volume_up_outlined,
            onPressed: () => showDialog<void>(
                context: playerOverlay(context),
                builder: (_) => AlertDialog(
                        title: const Text('Volume'),
                        content: SizedBox(
                            width: 300, child: PlayerVolume(cubit: cubit)),
                        actions: [
                          TextButton(
                              onPressed: () =>
                                  Navigator.pop(playerOverlay(context)),
                              child: const Text('Done'))
                        ]))),
      ]);
}

class PlayerVolume extends StatelessWidget {
  final SongPlayerCubit cubit;
  const PlayerVolume({super.key, required this.cubit});
  @override
  Widget build(BuildContext context) => BlocBuilder<SongPlayerCubit,
          SongPlayerState>(
      bloc: cubit,
      builder: (context, state) => Slider(
          value: state is SongPlayerLoaded ? state.volume : cubit.currentVolume,
          onChanged: cubit.setVolume,
          semanticFormatterCallback: (v) => '${(v * 100).round()} percent'));
}

class DesktopPlayer extends StatelessWidget {
  final SongPlayerCubit cubit;
  final VoidCallback onOpen;
  const DesktopPlayer({super.key, required this.cubit, required this.onOpen});
  @override
  Widget build(BuildContext context) => Container(
      height: 122,
      decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          border: Border(
              top: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant))),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      child: Row(children: [
        Expanded(
            flex: 3,
            child: BlocBuilder<SongPlayerCubit, SongPlayerState>(
                bloc: cubit,
                buildWhen: (a, b) =>
                    a is! SongPlayerLoaded ||
                    b is! SongPlayerLoaded ||
                    a.song != b.song ||
                    a.error != b.error,
                builder: (context, state) {
                  final song = state is SongPlayerLoaded ? state.song : null;
                  return Row(children: [
                    MusicArtwork(
                        url: song?.coverUrl,
                        seed: song?.title ?? 'idle',
                        size: 58),
                    const SizedBox(width: 14),
                    Expanded(
                        child: InkWell(
                            key: song == null ? null : const Key('mini-open'),
                            onTap: song == null ? null : onOpen,
                            child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                      song?.title ??
                                          'Your next favorite awaits',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13)),
                                  Text(
                                      state is SongPlayerLoaded &&
                                              state.error != null
                                          ? state.error!
                                          : song?.artist ??
                                              'Choose a track to start listening',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall),
                                ]))),
                    if (song != null && sl.isRegistered<FavoritesCubit>())
                      BlocBuilder<FavoritesCubit, FavoritesState>(
                          bloc: sl<FavoritesCubit>(),
                          builder: (context, state) => MusicIconButton(
                              label: 'Favorite',
                              selected: state.keys.contains(song.identity.key),
                              icon: state.keys.contains(song.identity.key)
                                  ? Icons.favorite_rounded
                                  : Icons.favorite_border,
                              onPressed:
                                  state.pending.contains(song.identity.key)
                                      ? null
                                      : () => sl<FavoritesCubit>()
                                          .toggle(song.identity))),
                  ]);
                })),
        const SizedBox(width: 24),
        Expanded(
            flex: 4,
            child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  PlaybackButtons(cubit: cubit),
                  PlaybackProgress(cubit: cubit, inline: true)
                ])),
        const SizedBox(width: 24),
        Expanded(
            flex: 3,
            child: Align(
                alignment: Alignment.centerRight,
                child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                      const AiRadioDjButton(),
                      MusicIconButton(
                          label: 'Playback queue',
                          icon: Icons.queue_music_rounded,
                          onPressed: () =>
                              showPlaybackQueue(playerOverlay(context), cubit)),
                      MusicIconButton(
                          label: 'Lyrics / Full player',
                          icon: Icons.lyrics_outlined,
                          onPressed: cubit.currentSong == null ? null : onOpen),
                      MusicIconButton(
                          label: 'Sleep timer',
                          icon: Icons.bedtime_outlined,
                          onPressed: cubit.currentSong == null
                              ? null
                              : () =>
                                  showSleepTimer(playerOverlay(context), cubit)),
                      const Icon(Icons.volume_up_outlined, size: 18),
                      SizedBox(width: 76, child: PlayerVolume(cubit: cubit)),
                      MusicIconButton(
                          label: 'Expand player',
                          icon: Icons.open_in_full_rounded,
                          onPressed: cubit.currentSong == null ? null : onOpen),
                    ])))),
      ]));
}
