import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:spotify/presentation/catalog/catalog_pages.dart';
import 'package:spotify/presentation/home/bloc/play_list_cubit.dart';
import 'package:spotify/presentation/home/bloc/play_list_state.dart';

class PlayList extends StatelessWidget {
  const PlayList({super.key});
  @override
  Widget build(BuildContext context) => BlocProvider(
      create: (_) => PlayListCubit()..getPlayList(),
      child:
          BlocBuilder<PlayListCubit, PlayListState>(builder: (context, state) {
        if (state is PlayListLoading) {
          return const Center(child: CircularProgressIndicator());
        }
        if (state is! PlayListLoaded) {
          return const Center(child: Text('Unable to load local music.'));
        }
        final List<SongEntity> songs = state.songs;
        return Padding(
            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 12),
            child: Column(children: [
              Row(children: [
                const Expanded(
                    child: Text('Local Music',
                        style: TextStyle(fontWeight: FontWeight.bold))),
                TextButton(
                    onPressed: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => const BrowsePage())),
                    child: const Text('See more'))
              ]),
              if (songs.isEmpty) const Text('No songs available'),
              for (final song in songs)
                CatalogSongTile(song: song, queue: songs),
            ]));
      }));
}
