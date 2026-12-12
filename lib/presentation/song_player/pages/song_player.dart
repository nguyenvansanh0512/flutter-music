import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:spotify/presentation/catalog/catalog_pages.dart';
import 'package:spotify/shared/widgets/favorite_button.dart';
import 'package:spotify/shared/widgets/music_ui.dart';
import 'package:spotify/shared/widgets/song_attribution.dart';
import 'package:spotify/shared/widgets/lyrics_display.dart';
import 'package:spotify/service_locator.dart';
import '../bloc/song_player_cubit.dart';
import '../bloc/song_player_state.dart';
import '../widgets/playback_ui.dart';
import '../widgets/premium_controls.dart';

class SongPlayerPage extends StatefulWidget {
  final SongEntity songEntity;
  final List<SongEntity>? queue;
  final bool resumeOnly;
  const SongPlayerPage(
      {super.key,
      required this.songEntity,
      this.queue,
      this.resumeOnly = false});
  @override
  State<SongPlayerPage> createState() => _SongPlayerPageState();
}

class _SongPlayerPageState extends State<SongPlayerPage> with RouteAware {
  late SongEntity song;
  late final SongPlayerCubit cubit;
  late final bool ownsCubit;
  StreamSubscription<SongPlayerState>? changes;
  PageRoute<dynamic>? route;
  bool lyrics = false;
  @override
  void initState() {
    super.initState();
    song = widget.songEntity;
    ownsCubit = !sl.isRegistered<SongPlayerCubit>();
    cubit = ownsCubit ? SongPlayerCubit() : sl<SongPlayerCubit>();
    changes = cubit.stream.listen((state) {
      if (!mounted || state is! SongPlayerLoaded) return;
      if (state.song == null) {
        setState(() {});
        return;
      }
      if (state.song != song) setState(() => song = state.song!);
    });
    if (widget.resumeOnly && cubit.currentSong != null) {
      song = cubit.currentSong!;
    } else {
      unawaited(cubit.selectSong(song, contextQueue: widget.queue));
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final value = ModalRoute.of(context);
    if (value is PageRoute && value != route) {
      if (route != null) playbackRouteObserver.unsubscribe(this);
      route = value;
      playbackRouteObserver.subscribe(this, value);
    }
  }

  @override
  void didPush() => markFullPlayer(true);
  @override
  void didPopNext() => markFullPlayer(true);
  @override
  void didPushNext() => markFullPlayer(false);
  @override
  void didPop() => markFullPlayer(false);
  @override
  void dispose() {
    playbackRouteObserver.unsubscribe(this);
    unawaited(changes?.cancel());
    if (ownsCubit) unawaited(cubit.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (cubit.state is SongPlayerLoaded &&
        (cubit.state as SongPlayerLoaded).song == null) {
      return Scaffold(
          appBar: AppBar(title: const Text('Player')),
          body: const MusicEmptyState(title: 'Select a song to play.'));
    }
    final width = MediaQuery.sizeOf(context).width;
    return Scaffold(
        appBar: AppBar(
            leading: MusicIconButton(
                label: 'Close full player',
                icon: Icons.keyboard_arrow_down_rounded,
                onPressed: () => Navigator.maybePop(context)),
            title:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('NOW PLAYING',
                  style: Theme.of(context)
                      .textTheme
                      .labelSmall
                      ?.copyWith(letterSpacing: 2)),
              Text(
                  song.source == SongSource.jamendo
                      ? 'From Jamendo'
                      : 'Your music collection',
                  style: Theme.of(context).textTheme.bodySmall)
            ]),
            actions: [
              MusicIconButton(
                  label: 'Playback queue',
                  icon: Icons.queue_music_rounded,
                  onPressed: () => showPlaybackQueue(context, cubit)),
              const SizedBox(width: 12)
            ]),
        body: Container(
            width: double.infinity,
            height: double.infinity,
            decoration: BoxDecoration(
                gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                  Theme.of(context).colorScheme.primary.withValues(alpha: .07),
                  Theme.of(context).scaffoldBackgroundColor,
                  Theme.of(context).colorScheme.surface
                ])),
            child: Row(children: [
              Expanded(child: LayoutBuilder(builder: (context, c) {
                final wide = c.maxWidth >= 850;
                final short = MediaQuery.sizeOf(context).height < 720;
                final artworkSize = math.min(
                    wide
                        ? 420.0
                        : math.min(
                            350.0,
                            MediaQuery.sizeOf(context).height *
                                (short ? .28 : .34)),
                    c.maxWidth - 48);
                final artwork = AnimatedSwitcher(
                    duration: Ui.motion(context),
                    child: MusicArtwork(
                        key: ValueKey(song.identity.key),
                        url: song.coverUrl,
                        seed: song.title,
                        size: artworkSize));
                final details = ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 500),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (!short) ...[
                            SourceBadge(song.source.name),
                            const SizedBox(height: 12)
                          ],
                          Row(children: [
                            Expanded(
                                child: Tooltip(
                                    message: song.title,
                                    child: Text(song.title,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: wide
                                            ? Theme.of(context)
                                                .textTheme
                                                .headlineLarge
                                            : Theme.of(context)
                                                .textTheme
                                                .headlineSmall))),
                            FavoriteButton(songEntity: song),
                            SongQueueMenu(song: song)
                          ]),
                          const SizedBox(height: 8),
                          SongArtistLink(
                              song: song,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant)),
                          SongAlbumLink(song: song),
                          SizedBox(height: short ? 16 : 28),
                          BlocBuilder<SongPlayerCubit, SongPlayerState>(
                              bloc: cubit,
                              buildWhen: (a, b) =>
                                  a is! SongPlayerLoaded ||
                                  b is! SongPlayerLoaded ||
                                  a.error != b.error ||
                                  a.isLoading != b.isLoading,
                              builder: (context, state) =>
                                  state is SongPlayerLoaded &&
                                          state.error != null
                                      ? MusicErrorState(
                                          message: state.error!,
                                          retry: cubit.retry)
                                      : const SizedBox.shrink()),
                          PlaybackProgress(cubit: cubit),
                          const SizedBox(height: 20),
                          PlaybackButtons(cubit: cubit, large: true),
                          const SizedBox(height: 20),
                          PlayerExtras(
                              cubit: cubit,
                              onLyrics: () => setState(() => lyrics = !lyrics)),
                          BlocBuilder<SongPlayerCubit, SongPlayerState>(
                              bloc: cubit,
                              builder: (context, state) => state
                                          is SongPlayerLoaded &&
                                      (state.sleepAtEnd ||
                                          state.sleepDeadline != null)
                                  ? Padding(
                                      padding: const EdgeInsets.only(top: 12),
                                      child: Text(sleepLabel(state),
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall))
                                  : const SizedBox.shrink()),
                          const SizedBox(height: 24),
                          SongAttribution(song: song),
                          if (song.lyricsUrl == null)
                            Text('Lyrics unavailable',
                                style: Theme.of(context).textTheme.bodySmall),
                        ]));
                if (lyrics) {
                  return Column(children: [
                    Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(children: [
                          Expanded(
                              child: Text('Lyrics',
                                  style:
                                      Theme.of(context).textTheme.titleLarge)),
                          TextButton(
                              onPressed: () => setState(() => lyrics = false),
                              child: const Text('Back to artwork'))
                        ])),
                    Expanded(child: PlayerLyrics(song: song, cubit: cubit)),
                    Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: PlaybackProgress(cubit: cubit)),
                    Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: PlaybackButtons(cubit: cubit)),
                  ]);
                }
                return SingleChildScrollView(
                    padding: EdgeInsets.all(wide
                        ? 48
                        : short
                            ? 16
                            : 24),
                    child: wide
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                                Expanded(child: Center(child: artwork)),
                                const SizedBox(width: 48),
                                Expanded(child: details)
                              ])
                        : Center(
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                artwork,
                                SizedBox(height: short ? 16 : 28),
                                details
                              ])));
              })),
              if (width >= 1400)
                Container(
                    width: 320,
                    decoration: BoxDecoration(
                        border: Border(
                            left: BorderSide(
                                color: Theme.of(context)
                                    .colorScheme
                                    .outlineVariant))),
                    child: QueueContents(cubit: cubit)),
            ])));
  }
}

class PlayerLyrics extends StatelessWidget {
  final SongEntity song;
  final SongPlayerCubit cubit;
  const PlayerLyrics({super.key, required this.song, required this.cubit});
  @override
  Widget build(BuildContext context) => song.lyricsUrl == null
      ? const MusicEmptyState(
          title: 'Let the music speak.',
          message: 'Lyrics are not available for this track.',
          icon: Icons.lyrics_outlined)
      : BlocBuilder<SongPlayerCubit, SongPlayerState>(
          bloc: cubit,
          builder: (context, state) => LyricsDisplay(
              key: ValueKey(song.identity.key),
              lyricsUrl: song.lyricsUrl!,
              currentPosition:
                  state is SongPlayerLoaded ? state.position : Duration.zero));
}
