import 'package:spotify/presentation/listening/listening_pages.dart';
import 'music_catalog_views.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:spotify/shared/widgets/music_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:spotify/domain/entities/catalog.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:spotify/domain/repositories/catalog_repository.dart';
import 'package:spotify/domain/repositories/favorites_repository.dart';
import 'package:spotify/presentation/song_player/bloc/song_player_cubit.dart';
import 'package:spotify/presentation/ai/ai_chorus_reels_page.dart';
import 'package:spotify/service_locator.dart';
import 'catalog_cubit.dart';

Stream<String?>? _users() => sl.isRegistered<FavoritesRepository>()
    ? sl<FavoritesRepository>().userChanges
    : null;
void openCatalog(BuildContext context, CatalogEntry entry) => Navigator.push(
    context,
    MaterialPageRoute(
        builder: (_) => entry.kind == CatalogKind.genres
            ? Scaffold(
                appBar: AppBar(title: Text(entry.name)),
                body: CatalogFeed(
                    query:
                        CatalogQuery(source: entry.source, genreId: entry.id)))
            : CatalogDetailPage(entry: entry)));

class SongArtistLink extends StatelessWidget {
  final SongEntity song;
  final TextStyle? style;
  final int maxLines;
  final TextOverflow overflow;
  const SongArtistLink(
      {super.key,
      required this.song,
      this.style,
      this.maxLines = 1,
      this.overflow = TextOverflow.ellipsis});
  @override
  Widget build(BuildContext context) => InkWell(
      onTap: !sl.isRegistered<CatalogRepository>() ||
              CatalogEntry.validId(song.source, song.artistId) == null
          ? null
          : () => openCatalog(
              context,
              CatalogEntry(
                  id: song.artistId!,
                  name: song.artist,
                  source: song.source,
                  kind: CatalogKind.artists)),
      child: Text(song.artist,
          style: style, maxLines: maxLines, overflow: overflow));
}

class SongAlbumLink extends StatelessWidget {
  final SongEntity song;
  const SongAlbumLink({super.key, required this.song});
  @override
  Widget build(BuildContext context) => song.album == null
      ? const SizedBox.shrink()
      : InkWell(
          onTap: !sl.isRegistered<CatalogRepository>() ||
                  CatalogEntry.validId(song.source, song.albumId) == null
              ? null
              : () => openCatalog(
                  context,
                  CatalogEntry(
                      id: song.albumId!,
                      name: song.album!,
                      artistId: song.artistId,
                      artistName: song.artist,
                      source: song.source,
                      kind: CatalogKind.albums)),
          child:
              Text(song.album!, maxLines: 1, overflow: TextOverflow.ellipsis));
}

class CatalogSongTile extends StatelessWidget {
  final SongEntity song;
  final List<SongEntity> queue;
  const CatalogSongTile({super.key, required this.song, required this.queue});
  @override
  Widget build(BuildContext context) => MusicSongRow(song: song, queue: queue);
}

class CatalogEntryTile extends StatelessWidget {
  final CatalogEntry entry;
  const CatalogEntryTile({super.key, required this.entry});
  @override
  Widget build(BuildContext context) => MusicCard(
      title: entry.name,
      subtitle: '${entry.kind.name} • ${entry.source.name}',
      image: entry.imageUrl,
      kind: entry.kind == CatalogKind.artists
          ? MusicCardKind.artist
          : MusicCardKind.album,
      onTap: () => openCatalog(context, entry));
}

class CatalogFeed extends StatefulWidget {
  final CatalogQuery query;
  final bool scrollable;
  const CatalogFeed({super.key, required this.query, this.scrollable = true});
  @override
  State<CatalogFeed> createState() => _CatalogFeedState();
}

class _CatalogFeedState extends State<CatalogFeed> {
  late final cubit = CatalogCubit(sl<CatalogRepository>(), widget.query,
      initialUser: sl.isRegistered<FavoritesRepository>()
          ? sl<FavoritesRepository>().userId
          : null,
      userChanges: _users());
  @override
  void initState() {
    super.initState();
    unawaited(cubit.load());
  }

  @override
  void dispose() {
    unawaited(cubit.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BlocBuilder<CatalogCubit, CatalogState>(
      bloc: cubit,
      builder: (context, state) {
        final page = state.page;
        final children = <Widget>[
          if (state.loading) const LoadingSkeleton(),
          if (state.error != null)
            CatalogRetry(error: state.error!, retry: () => cubit.load()),
          if (!state.loading && state.error == null && page.isEmpty)
            const Padding(
                padding: EdgeInsets.all(20),
                child: Text('No catalog results.')),
          if (page.songs.isNotEmpty)
            PlaybackListActions(songs: page.songs, partial: page.hasMore),
          if (page.entries.isNotEmpty) MusicEntryGrid(entries: page.entries),
          for (final song in page.songs)
            CatalogSongTile(song: song, queue: page.songs),
          if (page.hasMore)
            TextButton(
                onPressed: state.loading ? null : () => cubit.load(more: true),
                child: const Text('Load more')),
        ];
        return widget.scrollable
            ? ListView(padding: Ui.page(context), children: children)
            : Column(children: children);
      });
}

class CatalogRetry extends StatelessWidget {
  final String error;
  final VoidCallback retry;
  const CatalogRetry({super.key, required this.error, required this.retry});
  @override
  Widget build(BuildContext context) =>
      MusicErrorState(message: error, retry: retry);
}

class PlaybackListActions extends StatelessWidget {
  final List<SongEntity> songs;
  final bool partial;
  const PlaybackListActions(
      {super.key, required this.songs, this.partial = false});
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.all(8),
      child: Wrap(spacing: 8, children: [
        FilledButton(
            onPressed: () => sl<SongPlayerCubit>().playQueue(songs),
            child: Text(partial ? 'Play loaded tracks' : 'Play')),
        OutlinedButton(
            onPressed: () =>
                sl<SongPlayerCubit>().playQueue(songs, shuffle: true),
            child: const Text('Shuffle play')),
        TextButton(
            onPressed: () {
              for (final song in songs) {
                sl<SongPlayerCubit>().addToQueue(song);
              }
              ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Added to playback queue.')));
            },
            child: const Text('Add to queue'))
      ]));
}

class CatalogDetailPage extends StatefulWidget {
  final CatalogEntry entry;
  const CatalogDetailPage({super.key, required this.entry});
  @override
  State<CatalogDetailPage> createState() => _CatalogDetailPageState();
}

class _CatalogDetailPageState extends State<CatalogDetailPage> {
  late final header = CatalogCubit(
      sl<CatalogRepository>(),
      CatalogQuery(
          source: widget.entry.source,
          kind: widget.entry.kind,
          id: widget.entry.id),
      initialUser: sl.isRegistered<FavoritesRepository>()
          ? sl<FavoritesRepository>().userId
          : null,
      userChanges: _users());
  late final tracks = CatalogCubit(
      sl<CatalogRepository>(),
      CatalogQuery(
          source: widget.entry.source,
          artistId:
              widget.entry.kind == CatalogKind.artists ? widget.entry.id : null,
          albumId:
              widget.entry.kind == CatalogKind.albums ? widget.entry.id : null),
      initialUser: sl.isRegistered<FavoritesRepository>()
          ? sl<FavoritesRepository>().userId
          : null,
      userChanges: _users());
  bool albumsOpen = false, preparing = false;
  @override
  void initState() {
    super.initState();
    unawaited(header.load());
    unawaited(tracks.load());
  }

  @override
  void dispose() {
    unawaited(header.close());
    unawaited(tracks.close());
    super.dispose();
  }

  Future<void> playAll({bool shuffle = false}) async {
    if (preparing) return;
    setState(() => preparing = true);
    while (mounted && tracks.state.page.hasMore && tracks.state.error == null) {
      final before = tracks.state.page.songs.length;
      await tracks.load(more: true);
      if (tracks.state.page.songs.length <= before) break;
    }
    if (!mounted) return;
    setState(() => preparing = false);
    if (tracks.state.error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(tracks.state.error!)));
      return;
    }
    final songs = tracks.state.page.songs;
    if (songs.isNotEmpty) {
      await sl<SongPlayerCubit>().playQueue(songs, shuffle: shuffle);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(
          title: Text(widget.entry.name,
              maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: BlocBuilder<CatalogCubit, CatalogState>(
          bloc: header,
          builder: (context, h) {
            final entry = h.page.entries.firstOrNull ?? widget.entry;
            return ListView(children: [
              if (h.loading) const LinearProgressIndicator(),
              CatalogDetailHero(entry: entry),
              if (h.error != null)
                CatalogRetry(error: h.error!, retry: () => header.load()),
              if (entry.kind == CatalogKind.artists)
                Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(entry.source == SongSource.jamendo
                        ? 'Popular tracks'
                        : 'Latest local tracks')),
              BlocBuilder<CatalogCubit, CatalogState>(
                  bloc: tracks,
                  builder: (context, t) {
                    final songs = t.page.songs;
                    final known = !t.page.hasMore &&
                        songs.isNotEmpty &&
                        songs.every((s) => s.duration > 0 && s.available);
                    final seconds =
                        songs.fold<num>(0, (n, s) => n + s.duration).round();
                    return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text(
                                  '${songs.length}${t.page.hasMore ? '+ loaded' : ''} songs${known ? ' • ${seconds ~/ 60}m ${seconds % 60}s' : ''}')),
                          if (t.loading || preparing)
                            const LinearProgressIndicator(),
                          if (t.error != null)
                            CatalogRetry(
                                error: t.error!, retry: () => tracks.load()),
                          if (songs.isNotEmpty)
                            Wrap(spacing: 8, children: [
                              FilledButton(
                                  onPressed: t.loading || preparing
                                      ? null
                                      : () => playAll(),
                                  child: const Text('Play all')),
                              OutlinedButton(
                                  onPressed: t.loading || preparing
                                      ? null
                                      : () => playAll(shuffle: true),
                                  child: const Text('Shuffle play')),
                              TextButton(
                                  onPressed: () {
                                    for (final song in songs) {
                                      sl<SongPlayerCubit>().addToQueue(song);
                                    }
                                  },
                                  child: Text(t.page.hasMore
                                      ? 'Queue loaded tracks'
                                      : 'Add to queue'))
                            ]),
                          if (!t.loading && t.error == null && songs.isEmpty)
                            const Padding(
                                padding: EdgeInsets.all(16),
                                child: Text('No tracks available.')),
                          for (final song in songs)
                            CatalogSongTile(song: song, queue: songs),
                          if (t.page.hasMore)
                            TextButton(
                                onPressed: t.loading || preparing
                                    ? null
                                    : () => tracks.load(more: true),
                                child: const Text('Load more tracks')),
                        ]);
                  }),
              if (entry.kind == CatalogKind.artists)
                ExpansionTile(
                    title: const Text('Albums'),
                    onExpansionChanged: (value) =>
                        setState(() => albumsOpen = value),
                    children: [
                      if (albumsOpen)
                        CatalogFeed(
                            scrollable: false,
                            query: CatalogQuery(
                                source: entry.source,
                                kind: CatalogKind.albums,
                                artistId: entry.id))
                    ]),
            ]);
          }));
}

class BrowsePage extends StatefulWidget {
  final String initialSection;
  const BrowsePage({super.key, this.initialSection = 'Local Music'});
  @override
  State<BrowsePage> createState() => _BrowsePageState();
}

class _BrowsePageState extends State<BrowsePage> {
  late String section = widget.initialSection;
  String tag = '';
  SongSource source = SongSource.supabase;
  @override
  Widget build(BuildContext context) {
    final fixed = section == 'Local Music' ||
        section == 'Popular Tracks' ||
        section == 'Jamendo tags';
    final selected = section == 'Local Music'
        ? SongSource.supabase
        : section == 'Popular Tracks' || section == 'Jamendo tags'
            ? SongSource.jamendo
            : source;
    final query = CatalogQuery(
        source: selected,
        kind: switch (section) {
          'Artists' => CatalogKind.artists,
          'Albums' => CatalogKind.albums,
          'Browse Genres' => CatalogKind.genres,
          _ => CatalogKind.songs
        },
        mode: section == 'Popular Tracks' ? 'popular' : 'new_releases',
        genreId: section == 'Jamendo tags' && tag.isNotEmpty ? tag : null);
    return Scaffold(
        appBar: AppBar(title: const Text('Explore music'), actions: [
          MusicIconButton(
              label: 'AI Chorus Reels',
              icon: Icons.auto_awesome_rounded,
              onPressed: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const AiChorusReelsPage()))),
          MusicIconButton(
              label: 'App Charts',
              icon: Icons.leaderboard_outlined,
              onPressed: () => openListening(
                  context, const ListeningStatsPage(charts: true))),
          IconButton(
              tooltip: 'Unified search',
              onPressed: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const UnifiedSearchPage())),
              icon: const Icon(Icons.search))
        ]),
        body: Column(children: [
          Padding(
              padding: Ui.page(context),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Find your frequency.',
                        style: Theme.of(context).textTheme.headlineLarge),
                    const SizedBox(height: 8),
                    const Text('Independent sounds and your local collection.'),
                    const SizedBox(height: 24),
                    SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(children: [
                          for (final category in [
                            'Local Music',
                            'Popular Tracks',
                            'New Releases',
                            'Artists',
                            'Albums',
                            'Browse Genres',
                            'Jamendo tags'
                          ])
                            Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ChoiceChip(
                                    label: Text(category),
                                    selected: section == category,
                                    onSelected: (_) =>
                                        setState(() => section = category)))
                        ])),
                    if (!fixed && section != 'Browse Genres')
                      Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Wrap(spacing: 8, children: [
                            for (final provider in SongSource.values)
                              ChoiceChip(
                                  label: Text(provider == SongSource.supabase
                                      ? 'Local Music'
                                      : 'Jamendo'),
                                  selected: source == provider,
                                  onSelected: (_) =>
                                      setState(() => source = provider))
                          ]))
                  ])),
          if (section == 'Jamendo tags')
            Padding(
                padding: const EdgeInsets.all(12),
                child: TextField(
                    decoration: const InputDecoration(
                        labelText:
                            'Jamendo tag (e.g. rock) — not a local genre'),
                    onSubmitted: (v) {
                      final value = v.trim().toLowerCase();
                      if (RegExp(r'^[a-z]{2,24}$').hasMatch(value)) {
                        setState(() => tag = value);
                      }
                    })),
          Expanded(
              child: section == 'Jamendo tags' && tag.isEmpty
                  ? const Center(
                      child: Text('Submit a tag to check matching tracks.'))
                  : CatalogFeed(
                      key: ValueKey(section == 'Browse Genres'
                          ? 'native-genres'
                          : query.key),
                      query: section == 'Browse Genres'
                          ? const CatalogQuery(kind: CatalogKind.genres)
                          : query)),
        ]));
  }
}

class UnifiedSearchPage extends StatefulWidget {
  const UnifiedSearchPage({super.key});
  @override
  State<UnifiedSearchPage> createState() => _UnifiedSearchPageState();
}

class _UnifiedSearchPageState extends State<UnifiedSearchPage> {
  final text = TextEditingController();
  late final cubit = UnifiedSearchCubit(sl<CatalogRepository>(),
      initialUser: sl.isRegistered<FavoritesRepository>()
          ? sl<FavoritesRepository>().userId
          : null,
      userChanges: _users());
  CatalogKind? filter;
  @override
  void dispose() {
    text.dispose();
    unawaited(cubit.close());
    super.dispose();
  }

  void submit() => cubit.submit(text.text, kind: filter);
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Search all music')),
      body: Column(children: [
        Padding(
            padding: const EdgeInsets.all(12),
            child: MusicSearchField(controller: text, onSubmit: submit)),
        Wrap(spacing: 8, children: [
          for (final kind in [
            null,
            CatalogKind.songs,
            CatalogKind.artists,
            CatalogKind.albums
          ])
            ChoiceChip(
                label: Text(kind?.name ?? 'All'),
                selected: filter == kind,
                onSelected: (_) {
                  setState(() => filter = kind);
                  if (text.text.trim().isNotEmpty) submit();
                })
        ]),
        Expanded(
            child: BlocBuilder<UnifiedSearchCubit, UnifiedSearchState>(
                bloc: cubit,
                builder: (context, state) =>
                    ListView(padding: Ui.page(context), children: [
                      if (state.groups.isEmpty)
                        const MusicEmptyState(
                            title: 'Find your next favorite',
                            message:
                                'Search for a song, artist or album, then press Enter.',
                            icon: Icons.travel_explore),
                      for (final group in cubit.groups)
                        if (state.groups[group.key]
                            case final CatalogState value) ...[
                          Padding(
                              padding: const EdgeInsets.all(12),
                              child: Text(
                                  '${group.source.name} • ${group.kind.name}',
                                  style:
                                      Theme.of(context).textTheme.titleMedium)),
                          if (value.loading) const LoadingSkeleton(),
                          if (value.error != null)
                            CatalogRetry(
                                error: value.error!,
                                retry: () => cubit.retry(group)),
                          if (!value.loading &&
                              value.error == null &&
                              value.page.isEmpty)
                            const MusicEmptyState(
                                title: 'No matches yet',
                                message:
                                    'Try a different name or a shorter search.'),
                          if (value.page.entries.isNotEmpty)
                            MusicEntryGrid(entries: value.page.entries),
                          for (final song in value.page.songs)
                            CatalogSongTile(
                                song: song, queue: value.page.songs),
                          if (value.page.hasMore)
                            TextButton(
                                onPressed: value.loading
                                    ? null
                                    : () => cubit.more(group),
                                child: const Text('Load more')),
                        ]
                    ]))),
      ]));
}
