import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:spotify/domain/entities/catalog.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:spotify/presentation/song_player/bloc/song_player_cubit.dart';
import 'package:spotify/presentation/song_player/bloc/song_player_state.dart';
import 'package:spotify/presentation/song_player/pages/song_player.dart';
import 'package:spotify/presentation/song_player/widgets/playback_ui.dart';
import 'package:spotify/shared/widgets/music_ui.dart';
import 'package:spotify/shared/widgets/song_attribution.dart';
import 'package:spotify/shared/widgets/favorite_button.dart';
import 'package:spotify/service_locator.dart';
import 'catalog_pages.dart';

class MusicSongRow extends StatelessWidget {
  final SongEntity song;
  final List<SongEntity> queue;
  final VoidCallback? onPlay;
  final List<Widget> additionalActions;
  const MusicSongRow(
      {super.key,
      required this.song,
      required this.queue,
      this.onPlay,
      this.additionalActions = const []});
  @override
  Widget build(BuildContext context) {
    if (!sl.isRegistered<SongPlayerCubit>()) return _row(context, false, false);
    return BlocSelector<SongPlayerCubit, SongPlayerState, (String?, bool)>(
        bloc: sl<SongPlayerCubit>(),
        selector: (s) => s is SongPlayerLoaded
            ? (s.song?.identity.key, s.isPlaying)
            : (null, false),
        builder: (context, value) =>
            _row(context, value.$1 == song.identity.key, value.$2));
  }

  Widget _row(BuildContext context, bool current, bool playing) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: HoverSurface(
          selected: current,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          onTap: !song.available
              ? null
              : onPlay ??
                  () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) =>
                              SongPlayerPage(songEntity: song, queue: queue))),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Stack(alignment: Alignment.center, children: [
                MusicArtwork(url: song.coverUrl, seed: song.title, size: 44),
                if (current)
                  Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                          color: Theme.of(context)
                              .scaffoldBackgroundColor
                              .withValues(alpha: .7),
                          borderRadius: BorderRadius.circular(10)),
                      child: Icon(
                          playing
                              ? Icons.graphic_eq_rounded
                              : Icons.pause_rounded,
                          color: Theme.of(context).colorScheme.primary,
                          size: 22))
              ]),
              const SizedBox(width: 14),
              Expanded(
                  flex: 3,
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(song.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: current
                                    ? Theme.of(context).colorScheme.primary
                                    : null)),
                        const SizedBox(height: 4),
                        SongArtistLink(
                            song: song,
                            style: Theme.of(context).textTheme.bodySmall)
                      ])),
              if (MediaQuery.sizeOf(context).width >= 760) ...[
                const SizedBox(width: 16),
                Expanded(flex: 2, child: SongAlbumLink(song: song))
              ],
              if (MediaQuery.sizeOf(context).width >= 600)
                Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                        song.duration > 0
                            ? '${song.duration ~/ 60}:${(song.duration.toInt() % 60).toString().padLeft(2, '0')}'
                            : '—',
                        style: Theme.of(context).textTheme.bodySmall)),
              FavoriteButton(songEntity: song),
              SongQueueMenu(song: song, contextQueue: queue),
              if (MediaQuery.sizeOf(context).width >= 760) ...additionalActions,
            ]),
            if (additionalActions.isNotEmpty &&
                MediaQuery.sizeOf(context).width < 760)
              Align(
                  alignment: Alignment.centerRight,
                  child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: additionalActions)),
            if (!song.available)
              Text(song.unavailableReason ?? 'Unavailable — removable',
                  style: Theme.of(context).textTheme.bodySmall),
            if (song.source == SongSource.jamendo)
              Padding(
                  padding: const EdgeInsets.only(left: 54, top: 2),
                  child: SongAttribution(song: song, compact: true)),
          ])));
}

class MusicEntryGrid extends StatelessWidget {
  final List<CatalogEntry> entries;
  const MusicEntryGrid({super.key, required this.entries});
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final columns =
            c.maxWidth < 600 ? 2 : (c.maxWidth / 210).floor().clamp(2, 6);
        return GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: entries.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                crossAxisSpacing: 16,
                mainAxisSpacing: 16,
                childAspectRatio: .68),
            itemBuilder: (context, index) {
              final entry = entries[index];
              return MusicCard(
                  title: entry.name,
                  subtitle: entry.source == SongSource.supabase
                      ? 'Local catalog'
                      : entry.source.name,
                  image: entry.imageUrl,
                  kind: entry.kind == CatalogKind.artists
                      ? MusicCardKind.artist
                      : entry.kind == CatalogKind.genres
                          ? MusicCardKind.genre
                          : MusicCardKind.album,
                  onTap: () => openCatalog(context, entry));
            });
      });
}

class CatalogDetailHero extends StatelessWidget {
  final CatalogEntry entry;
  const CatalogDetailHero({super.key, required this.entry});
  @override
  Widget build(BuildContext context) => Padding(
      padding: Ui.page(context),
      child: LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth >= 650;
        final art = MusicArtwork(
            url: entry.imageUrl,
            seed: entry.name,
            size: wide ? 220 : 168,
            circle: entry.kind == CatalogKind.artists,
            icon: entry.kind == CatalogKind.artists
                ? Icons.person_outline
                : Icons.album_outlined);
        final data =
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SourceBadge(entry.source.name),
          const SizedBox(height: 16),
          Text(entry.name,
              style: wide
                  ? Theme.of(context).textTheme.displayMedium
                  : Theme.of(context).textTheme.headlineLarge),
          const SizedBox(height: 12),
          if (entry.description?.isNotEmpty == true)
            Text(entry.description!,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant)),
          if (entry.releaseDate != null)
            Text(entry.releaseDate!.toIso8601String().substring(0, 10),
                style: Theme.of(context).textTheme.bodySmall),
          if (CatalogEntry.validId(entry.source, entry.artistId) != null)
            TextButton.icon(
                onPressed: () => openCatalog(
                    context,
                    CatalogEntry(
                        id: entry.artistId!,
                        name: entry.artistName ?? 'Artist',
                        source: entry.source,
                        kind: CatalogKind.artists)),
                icon: const Icon(Icons.person_outline, size: 16),
                label: Text(entry.artistName ?? 'View artist')),
        ]);
        return DecoratedBox(
            decoration: BoxDecoration(
                gradient: LinearGradient(colors: [
                  Theme.of(context).colorScheme.primary.withValues(alpha: .08),
                  Colors.transparent
                ]),
                borderRadius: BorderRadius.circular(20)),
            child: Padding(
                padding: const EdgeInsets.all(24),
                child: wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                            art,
                            const SizedBox(width: 32),
                            Expanded(child: data)
                          ])
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                            Center(child: art),
                            const SizedBox(height: 24),
                            data
                          ])));
      }));
}
