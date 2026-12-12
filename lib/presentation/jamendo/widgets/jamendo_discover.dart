import 'package:spotify/presentation/song_player/widgets/playback_ui.dart';
import 'package:flutter/material.dart';
import 'package:spotify/presentation/catalog/catalog_pages.dart';
import 'package:spotify/shared/widgets/favorite_button.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:spotify/domain/usecases/get_jamendo_tracks_usecase.dart';
import 'package:spotify/presentation/jamendo/bloc/jamendo_cubit.dart';
import 'package:spotify/presentation/jamendo/bloc/jamendo_state.dart';
import 'package:spotify/presentation/song_player/pages/song_player.dart';
import 'package:spotify/service_locator.dart';
import 'package:spotify/shared/widgets/song_attribution.dart';

class JamendoDiscover extends StatefulWidget {
  final GetJamendoTracksUseCase? getTracks;
  const JamendoDiscover({super.key, this.getTracks});

  @override
  State<JamendoDiscover> createState() => _JamendoDiscoverState();
}

class _JamendoDiscoverState extends State<JamendoDiscover> {
  final _search = TextEditingController();
  late final JamendoCubit _cubit;

  @override
  void initState() {
    super.initState();
    _cubit = JamendoCubit(widget.getTracks ?? sl<GetJamendoTracksUseCase>())
      ..load();
  }

  @override
  void dispose() {
    _search.dispose();
    _cubit.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(16),
        child: BlocProvider.value(
          value: _cubit,
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Popular Tracks — Jamendo',
                style: Theme.of(context).textTheme.titleLarge),
            const Text('Experimental • Stream music from Jamendo'),
            const SizedBox(height: 12),
            TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              onSubmitted: (query) => _cubit.load(query: query),
              decoration: InputDecoration(
                labelText: 'Search Jamendo by track or artist',
                suffixIcon: IconButton(
                  tooltip: 'Search Jamendo',
                  icon: const Icon(Icons.search),
                  onPressed: () => _cubit.load(query: _search.text),
                ),
              ),
            ),
            const SizedBox(height: 12),
            BlocBuilder<JamendoCubit, JamendoState>(builder: (context, state) {
              if (state is JamendoLoading) {
                return const Center(
                    child: Padding(
                        padding: EdgeInsets.all(24),
                        child: CircularProgressIndicator()));
              }
              if (state is JamendoError) {
                return Column(children: [
                  Text(state.message),
                  TextButton(
                      onPressed: _cubit.retry, child: const Text('Retry')),
                ]);
              }
              if (state is JamendoLoaded) {
                if (state.tracks.isEmpty) {
                  return Column(children: [
                    const Text('No Jamendo tracks found.'),
                    TextButton(
                        onPressed: _cubit.retry, child: const Text('Retry')),
                  ]);
                }
                return Column(children: [
                  ...state.tracks.map(_track),
                  if (state.warning != null) Text(state.warning!),
                  if (state.hasMore)
                    TextButton(
                        onPressed: state.loadingMore ? null : _cubit.more,
                        child:
                            Text(state.loadingMore ? 'Loading…' : 'Load more')),
                ]);
              }
              return const SizedBox.shrink();
            }),
          ]),
        ),
      );

  Widget _track(SongEntity track) => Card(
        key: ValueKey(track.songId),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: SizedBox(
                  width: 56,
                  height: 56,
                  child: track.coverUrl == null
                      ? const Icon(Icons.music_note)
                      : Image.network(track.coverUrl!,
                          fit: BoxFit.cover,
                          errorBuilder: (_, error, stack) =>
                              const Icon(Icons.music_note))),
              title: Text(track.title,
                  maxLines: 2, overflow: TextOverflow.ellipsis),
              subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SongArtistLink(song: track),
                    SongAlbumLink(song: track),
                    Text(
                        '${track.duration ~/ 60}:${(track.duration.toInt() % 60).toString().padLeft(2, '0')}'),
                  ]),
              trailing: IconButton(
                tooltip:
                    track.url.isEmpty ? 'Audio unavailable' : 'Open player',
                icon: const Icon(Icons.play_circle),
                onPressed: track.url.isEmpty
                    ? null
                    : () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => SongPlayerPage(
                                songEntity: track,
                                queue:
                                    (_cubit.state as JamendoLoaded).tracks))),
              ),
            ),
            if (track.url.isEmpty)
              const Text('Audio unavailable for this track.'),
            Row(children: [
              Expanded(child: SongAttribution(song: track)),
              FavoriteButton(songEntity: track),
              SongQueueMenu(
                  song: track,
                  contextQueue: (_cubit.state as JamendoLoaded).tracks)
            ]),
          ]),
        ),
      );
}
