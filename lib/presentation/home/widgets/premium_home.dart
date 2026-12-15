import 'package:spotify/domain/listening/listening.dart';
import 'package:spotify/presentation/listening/listening_pages.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:spotify/domain/entities/catalog.dart';
import 'package:spotify/presentation/catalog/catalog_pages.dart';
import 'package:spotify/presentation/jamendo/bloc/jamendo_cubit.dart';
import 'package:spotify/presentation/jamendo/bloc/jamendo_state.dart';
import 'package:spotify/presentation/library/library_pages.dart';
import 'package:spotify/presentation/profile/pages/profile.dart';
import 'package:spotify/presentation/song_player/pages/song_player.dart';
import 'package:spotify/presentation/song_player/bloc/song_player_cubit.dart';
import 'package:spotify/presentation/song_player/widgets/playback_ui.dart';
import 'package:spotify/service_locator.dart';
import 'package:spotify/shared/widgets/music_ui.dart';
import 'package:spotify/shared/widgets/song_attribution.dart';
import 'package:spotify/presentation/ai/ai_chorus_reels_page.dart';
import 'package:spotify/presentation/ai/ai_studio_page.dart';
import 'play_list.dart';

class PremiumHomeBody extends StatelessWidget {
  final JamendoCubit catalog;
  const PremiumHomeBody({super.key, required this.catalog});
  void _browse(BuildContext context, [String section = 'Local Music']) =>
      Navigator.push(
          context,
          MaterialPageRoute(
              settings: const RouteSettings(name: 'explore'),
              builder: (_) => BrowsePage(initialSection: section)));
  @override
  Widget build(BuildContext context) => BlocBuilder<JamendoCubit, JamendoState>(
      bloc: catalog,
      builder: (context, state) {
        final songs = state is JamendoLoaded ? state.tracks : <SongEntity>[];
        final artists = <String, SongEntity>{}, albums = <String, SongEntity>{};
        for (final song in songs) {
          if (CatalogEntry.validId(song.source, song.artistId) != null) {
            artists.putIfAbsent(
                '${song.source.name}:${song.artistId}', () => song);
          }
          if (CatalogEntry.validId(song.source, song.albumId) != null &&
              song.album != null) {
            albums.putIfAbsent(
                '${song.source.name}:${song.albumId}', () => song);
          }
        }
        return ListView(padding: Ui.page(context), children: [
          MusicHero(
              title: 'Find your next\nobsession.',
              description:
                  'Independent sounds. Familiar favorites.\nA little more room for what moves you.',
              artwork: songs.isEmpty
                  ? null
                  : Transform.rotate(
                      angle: -.075,
                      child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 260),
                          child: MusicArtwork(
                              url: songs.first.coverUrl,
                              seed: songs.first.title))),
              actions: [
                MusicButton(
                    label: 'Explore music',
                    icon: Icons.explore_outlined,
                    onPressed: () => _browse(context)),
                if (MediaQuery.sizeOf(context).width >= 600)
                  MusicButton(
                      label: 'Your Library',
                      icon: Icons.library_music_outlined,
                      secondary: true,
                      onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              settings: const RouteSettings(name: 'library'),
                              builder: (_) => const YourLibraryPage())))
              ]),
          const SizedBox(height: 24),
          Wrap(spacing: 12, runSpacing: 12, children: [
            ActionChip(
                avatar: const Icon(Icons.auto_awesome_rounded, size: 18),
                label: const Text('AI Mood Studio'),
                onPressed: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const AiStudioPage()))),
            ActionChip(
                avatar: const Icon(Icons.electric_bolt_rounded, size: 18),
                label: const Text('AI Chorus Reels'),
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const AiChorusReelsPage()))),
            ActionChip(
                avatar: const Icon(Icons.favorite_border, size: 18),
                label: const Text('Liked Songs'),
                onPressed: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const ProfilePage()))),
            ActionChip(
                avatar: const Icon(Icons.new_releases_outlined, size: 18),
                label: const Text('New releases'),
                onPressed: () => _browse(context, 'New Releases')),
            ActionChip(
                avatar: const Icon(Icons.grid_view_rounded, size: 18),
                label: const Text('Browse genres'),
                onPressed: () => _browse(context, 'Browse Genres')),
          ]),
          SectionHeader('On heavy rotation',
              subtitle: 'Popular tracks from the Jamendo community',
              onSeeAll: () => _browse(context, 'Popular Tracks')),
          if (state is JamendoLoading) const LoadingSkeleton(),
          if (state is JamendoError)
            MusicErrorState(message: state.message, retry: catalog.retry),
          if (state is JamendoLoaded && songs.isEmpty)
            const MusicEmptyState(
                title: 'A quiet moment.',
                message: 'No popular tracks are available right now.'),
          if (songs.isNotEmpty)
            _carousel(context, [
              for (final song in songs.take(10))
                MusicCard(
                    title: song.title,
                    subtitle: song.artist,
                    image: song.coverUrl,
                    kind: MusicCardKind.track,
                    menu: SongQueueMenu(song: song, contextQueue: songs),
                    footer: SongAttribution(song: song, compact: true),
                    onPlay: () => sl<SongPlayerCubit>()
                        .selectSong(song, contextQueue: songs, autoPlay: true),
                    onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => SongPlayerPage(
                                songEntity: song, queue: songs))))
            ]),
          if (sl.isRegistered<ListeningRepository>())
            ListeningHome(
                key: const ValueKey('home-listening'), candidates: songs),
          SectionHeader('Fresh perspectives',
              subtitle: 'Discover new releases, one section at a time.',
              onSeeAll: () => _browse(context, 'New Releases')),
          HoverSurface(
              onTap: () => _browse(context, 'New Releases'),
              padding: const EdgeInsets.all(24),
              child: Row(children: [
                const MusicArtwork(
                    seed: 'releases',
                    size: 64,
                    icon: Icons.new_releases_outlined),
                const SizedBox(width: 20),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text('Something you haven’t heard yet.',
                          style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 6),
                      Text('Open the latest releases from both catalogs.',
                          style: Theme.of(context).textTheme.bodySmall)
                    ])),
                const Icon(Icons.arrow_forward_rounded)
              ])),
          if (artists.isNotEmpty) ...[
            SectionHeader('Meet the artists',
                subtitle: 'The people behind the sound',
                onSeeAll: () => _browse(context, 'Artists')),
            _carousel(context, [
              for (final song in artists.values.take(8))
                MusicCard(
                    title: song.artist,
                    subtitle: 'Artist • Jamendo',
                    kind: MusicCardKind.artist,
                    onTap: () => openCatalog(
                        context,
                        CatalogEntry(
                            id: song.artistId!,
                            name: song.artist,
                            source: song.source,
                            kind: CatalogKind.artists)))
            ])
          ],
          if (albums.isNotEmpty) ...[
            SectionHeader('Worth a full listen',
                subtitle: 'Albums from today’s selection',
                onSeeAll: () => _browse(context, 'Albums')),
            _carousel(context, [
              for (final song in albums.values.take(8))
                MusicCard(
                    title: song.album!,
                    subtitle: song.artist,
                    image: song.coverUrl,
                    kind: MusicCardKind.album,
                    onTap: () => openCatalog(
                        context,
                        CatalogEntry(
                            id: song.albumId!,
                            name: song.album!,
                            source: song.source,
                            artistId: song.artistId,
                            artistName: song.artist,
                            kind: CatalogKind.albums)))
            ])
          ],
          SectionHeader('Explore your sound',
              subtitle: 'Real catalogs. A world of possibilities.'),
          LayoutBuilder(
              builder: (context, c) =>
                  Wrap(spacing: 16, runSpacing: 16, children: [
                    for (final item in [
                      (
                        'Browse Genres',
                        Icons.category_outlined,
                        'From your local music'
                      ),
                      (
                        'Jamendo tags',
                        Icons.tag_rounded,
                        'Find a mood or a sound'
                      )
                    ])
                      SizedBox(
                          width: c.maxWidth < 600
                              ? c.maxWidth
                              : (c.maxWidth - 16) / 2,
                          child: HoverSurface(
                              onTap: () => _browse(context, item.$1),
                              padding: const EdgeInsets.all(24),
                              child: Row(children: [
                                Icon(item.$2,
                                    size: 30,
                                    color:
                                        Theme.of(context).colorScheme.primary),
                                const SizedBox(width: 20),
                                Expanded(
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                      Text(item.$1,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium),
                                      Text(item.$3,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall)
                                    ])),
                                const Icon(Icons.arrow_forward_rounded)
                              ])))
                  ])),
          const PlayList(),
          const SizedBox(height: 32),
          Text(
              'Music provided by Jamendo. Every track keeps its original license and attribution.',
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 24),
        ]);
      });
  Widget _carousel(BuildContext context, List<Widget> cards) {
    final width = MediaQuery.sizeOf(context).width < 600 ? 164.0 : 190.0;
    return SizedBox(
        height: width + 106,
        child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: cards.length,
            separatorBuilder: (_, i) => const SizedBox(width: 12),
            itemBuilder: (_, i) => SizedBox(width: width, child: cards[i])));
  }
}
