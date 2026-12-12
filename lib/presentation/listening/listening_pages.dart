import 'package:spotify/shared/widgets/song_attribution.dart';
import 'package:spotify/presentation/song_player/widgets/playback_ui.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spotify/domain/listening/listening.dart';
import 'package:spotify/domain/listening/listening_tracker.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:spotify/presentation/catalog/music_catalog_views.dart';
import 'package:spotify/presentation/catalog/catalog_pages.dart';
import 'package:spotify/domain/entities/catalog.dart';
import 'package:spotify/presentation/song_player/bloc/song_player_cubit.dart';
import 'package:spotify/presentation/song_player/pages/song_player.dart';
import 'package:spotify/shared/bloc/favorites/favorites_cubit.dart';
import 'package:spotify/shared/widgets/music_ui.dart';
import 'package:spotify/service_locator.dart';

void openListening(BuildContext context, Widget page) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => page));
String listeningTime(int ms) =>
    ms < 60000 ? '${ms ~/ 1000}s' : '${(ms / 60000).toStringAsFixed(1)} min';
String historyDay(DateTime date, {DateTime? now}) {
  final day = date.toUtc().add(const Duration(hours: 7));
  final today = (now ?? DateTime.now()).toUtc().add(const Duration(hours: 7));
  final a = DateTime.utc(day.year, day.month, day.day),
      b = DateTime.utc(today.year, today.month, today.day);
  final difference = b.difference(a).inDays;
  return difference == 0
      ? 'Today'
      : difference == 1
          ? 'Yesterday'
          : '${day.day}/${day.month}/${day.year}';
}

class HistoryPrivacyControl extends StatelessWidget {
  const HistoryPrivacyControl({super.key});
  @override
  Widget build(BuildContext context) {
    if (!sl.isRegistered<ListeningTracker>()) return const SizedBox.shrink();
    final tracker = sl<ListeningTracker>();
    return BlocBuilder<ListeningTracker, TrackingStatus>(
        bloc: tracker,
        builder: (context, state) => HoverSurface(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Record listening history'),
                      subtitle: const Text(
                          'Opt-in on this device. Off by default. Playback always works.'),
                      value: state.enabled,
                      onChanged: (value) async {
                        if (value) tracker.repository.retryAvailability();
                        tracker.setEnabled(value);
                        if (value) {
                          tracker.begin(sl<SongPlayerCubit>().currentSong);
                        }
                        final prefs = await SharedPreferences.getInstance();
                        await prefs.setBool(
                            'listening_history_opt_in_v1', value);
                      }),
                  if (state.message != null)
                    TextButton(
                        onPressed: () {
                          tracker.repository.retryAvailability();
                          tracker.setEnabled(true);
                          tracker.begin(sl<SongPlayerCubit>().currentSong);
                        },
                        child: const Text('Retry recording')),
                  if (state.message != null)
                    Text(state.message!,
                        style: Theme.of(context).textTheme.bodySmall),
                  const Text(
                      'Turning off discards unsent checkpoints. Existing history stays until you delete it.'),
                  TextButton(
                      onPressed: () =>
                          openListening(context, const ListeningHistoryPage()),
                      child: const Text('View listening history'))
                ])));
  }
}

class ListeningHistoryPage extends StatefulWidget {
  const ListeningHistoryPage({super.key});
  @override
  State<ListeningHistoryPage> createState() => _HistoryState();
}

class _HistoryState extends State<ListeningHistoryPage> {
  late final repo = sl<ListeningRepository>();
  List<ListeningEntry> entries = [];
  String? error, warning;
  bool loading = false, more = false;
  int epoch = 0, offset = 0;
  StreamSubscription<String?>? auth;
  @override
  void initState() {
    super.initState();
    auth = repo.userChanges.listen((_) {
      ++epoch;
      setState(() {
        entries = [];
        error = null;
      });
      load();
    });
    load();
  }

  @override
  void dispose() {
    ++epoch;
    unawaited(auth?.cancel());
    super.dispose();
  }

  Future<void> load({bool append = false}) async {
    if (loading && append) return;
    final ticket = ++epoch;
    setState(() {
      loading = true;
      error = null;
      if (!append) {
        entries = [];
        offset = 0;
      }
    });
    final result = await repo.history(offset: append ? offset : 0);
    if (!mounted || ticket != epoch) return;
    setState(() {
      loading = false;
      result.fold((e) => error = e, (p) {
        offset += p.entries.length;
        entries = {
          for (final e in [...entries, ...p.entries]) e.id: e
        }.values.toList();
        more = p.hasMore;
        warning = p.warning;
      });
    });
  }

  Future<void> remove({ListeningEntry? entry}) async {
    final all = entry == null;
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                title: Text(
                    all ? 'Clear listening history?' : 'Delete this session?'),
                content: Text(all
                    ? 'This removes your history and recalculates personal statistics and App Charts. Songs, Favorites and Playlists stay. The current session will not be added again.'
                    : 'Only this listening session is removed. The original song stays.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Delete'))
                ]));
    if (confirmed != true || !mounted) return;
    if (sl.isRegistered<ListeningTracker>()) {
      sl<ListeningTracker>().forget(id: entry?.id, all: all);
    }
    final result = await repo.delete(id: entry?.id, all: all);
    if (!mounted) return;
    result.fold((e) => musicToast(context, e), (_) => load());
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Listening History'), actions: [
        MusicIconButton(
            label: 'Refresh history',
            icon: Icons.refresh,
            onPressed: () => load()),
        MusicIconButton(
            label: 'Clear listening history',
            icon: Icons.delete_sweep_outlined,
            onPressed: entries.isEmpty ? null : () => remove())
      ]),
      body: ListView(padding: Ui.page(context), children: [
        const SectionHeader('Your listening journey',
            subtitle: 'Private sessions · dates in Vietnam time (UTC+7)'),
        const HistoryPrivacyControl(),
        if (loading) const LoadingSkeleton(),
        if (error != null)
          MusicErrorState(
              message: error!,
              retry: () {
                repo.retryAvailability();
                load();
              }),
        if (warning != null) Text(warning!),
        if (!loading && error == null && entries.isEmpty)
          const MusicEmptyState(
              title: 'A fresh start',
              message:
                  'Opt in, then listen for 2 seconds (or 80% of a very short track). Opening a player alone is not a listen.',
              icon: Icons.history),
        for (var i = 0; i < entries.length; i++) ...[
          if (i == 0 ||
              historyDay(entries[i].last) != historyDay(entries[i - 1].last))
            SectionHeader(historyDay(entries[i].last)),
          MusicSongRow(
              key: ValueKey(entries[i].id),
              song: entries[i].song,
              queue: entries.map((e) => e.song).toList(),
              additionalActions: [
                MusicIconButton(
                    label: 'Delete session',
                    icon: Icons.delete_outline,
                    onPressed: () => remove(entry: entries[i]))
              ]),
          Padding(
              padding: const EdgeInsets.only(left: 12, bottom: 12),
              child: Text(
                  '${entries[i].last.toUtc().add(const Duration(hours: 7)).toIso8601String().substring(11, 16)} · ${listeningTime(entries[i].milliseconds)} heard${entries[i].qualified ? ' · Qualified play' : ''}',
                  style: Theme.of(context).textTheme.bodySmall))
        ],
        if (more)
          TextButton(
              onPressed: loading ? null : () => load(append: true),
              child: const Text('Load more'))
      ]));
}

class ListeningStatsPage extends StatefulWidget {
  final bool charts;
  final bool initialLocal;
  const ListeningStatsPage(
      {super.key, this.charts = false, this.initialLocal = false});
  @override
  State<ListeningStatsPage> createState() => _StatsState();
}

class _StatsState extends State<ListeningStatsPage> {
  late final repo = sl<ListeningRepository>();
  int days = 7, ticket = 0;
  String period = 'week';
  bool local = false, loading = false;
  String? error;
  ListeningStats? stats;
  List<Map<String, dynamic>> ranks = [];
  List<SongEntity> songs = [];
  StreamSubscription<String?>? auth;
  @override
  void initState() {
    super.initState();
    local = widget.initialLocal;
    auth = repo.userChanges.listen((_) {
      stats = null;
      songs = [];
      ranks = [];
      load();
    });
    load();
  }

  @override
  void dispose() {
    ++ticket;
    unawaited(auth?.cancel());
    super.dispose();
  }

  Future<void> load() async {
    final current = ++ticket;
    setState(() {
      loading = true;
      error = null;
      stats = null;
      ranks = [];
      songs = [];
    });
    if (widget.charts) {
      final result = await repo.charts(period, local: local);
      if (!mounted || current != ticket) return;
      result.fold((e) => error = e, (v) => ranks = v);
    } else {
      final result = await repo.stats(days);
      if (!mounted || current != ticket) return;
      result.fold((e) => error = e, (v) {
        stats = v;
        ranks = v.songs;
      });
    }
    if (error == null && ranks.isNotEmpty) {
      final result = await repo.resolve(ranks
          .map((r) => SongIdentity(
              SongSource.values.byName(r['source'] as String),
              r['source_id'] as String))
          .toList());
      if (!mounted || current != ticket) return;
      result.fold((e) => error = e, (v) => songs = v);
    }
    if (mounted && current == ticket) setState(() => loading = false);
  }

  Widget _metric(String name, String value) => HoverSurface(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(name, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 12),
        Text(value, style: Theme.of(context).textTheme.headlineSmall)
      ]));
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(
          title:
              Text(widget.charts ? 'App Music Charts' : 'My Listening Stats'),
          actions: [
            MusicIconButton(
                label: 'Refresh statistics',
                icon: Icons.refresh,
                onPressed: load)
          ]),
      body: ListView(padding: Ui.page(context), children: [
        MusicHero(
            eyebrow: widget.charts ? 'LISTENED HERE' : 'YOUR SOUND IN NUMBERS',
            title: widget.charts
                ? 'The community’s rotation.'
                : 'Every minute has a melody.',
            description: widget.charts
                ? 'Qualified plays inside this app. Separate from Jamendo Popular Tracks.'
                : 'Your private listening activity. Vietnam time · UTC+7.'),
        const SizedBox(height: 24),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (widget.charts) ...[
            for (final p in ['day', 'week', 'month'])
              ChoiceChip(
                  label: Text(p == 'day'
                      ? 'Today'
                      : p == 'week'
                          ? 'This week'
                          : 'This month'),
                  selected: period == p,
                  onSelected: (_) {
                    period = p;
                    load();
                  }),
            FilterChip(
                label: const Text('Local Music only'),
                selected: local,
                onSelected: (v) {
                  local = v;
                  load();
                })
          ] else
            for (final d in [7, 30, 0])
              ChoiceChip(
                  label: Text(d == 0 ? 'All time' : '$d days'),
                  selected: days == d,
                  onSelected: (_) {
                    days = d;
                    load();
                  })
        ]),
        if (loading) const LoadingSkeleton(),
        if (error != null)
          MusicErrorState(
              message: error!,
              retry: () {
                repo.retryAvailability();
                load();
              }),
        if (widget.charts && !loading && error == null && ranks.isEmpty)
          const MusicEmptyState(
              title: 'Not enough listening activity yet',
              message:
                  'A track needs at least 5 distinct listeners before appearing. No personal histories are published.',
              icon: Icons.bar_chart),
        if (stats case final ListeningStats s) ...[
          const SizedBox(height: 24),
          LayoutBuilder(
              builder: (context, c) => GridView.count(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      crossAxisCount: c.maxWidth < 650 ? 2 : 4,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: c.maxWidth < 400 ? 1.2 : 1.7,
                      children: [
                        _metric('Time listened', listeningTime(s.milliseconds)),
                        _metric('Listening sessions', '${s.sessions}'),
                        _metric('Qualified plays', '${s.qualified}'),
                        _metric('Different tracks', '${s.unique}')
                      ])),
          const SectionHeader('Listening by day',
              subtitle:
                  'Actual listening time; sessions assigned to their start date. All-time chart shows at most 90 days.'),
          if (s.days.isEmpty)
            const MusicEmptyState(title: 'Your first chapter is still ahead')
          else
            ListeningBars(days: s.days),
          const SectionHeader('Top Songs',
              subtitle: 'Qualified plays, then actual time listened'),
        ],
        for (var i = 0; i < songs.length; i++)
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
                padding: const EdgeInsets.all(12),
                child:
                    Text('#${i + 1} · ${ranks[i]['plays']} qualified plays')),
            MusicSongRow(song: songs[i], queue: songs)
          ]),
        if (stats case final ListeningStats s) ...[
          const SectionHeader('Top Artists',
              subtitle: 'Artist identities stay separate across sources'),
          if (s.artists.isEmpty)
            const MusicEmptyState(title: 'No verified artist identities yet'),
          for (final r in s.artists)
            Builder(builder: (context) {
              final matches = songs.where((song) =>
                  song.source.name == r['source'] &&
                  song.artistId == r['source_id']);
              final name = r['name'] as String? ??
                  (matches.isEmpty
                      ? '${r['source']} artist #${r['source_id']}'
                      : matches.first.artist);
              return ListTile(
                  leading: const MusicArtwork(
                      size: 44, circle: true, icon: Icons.person_outline),
                  title: Text(name),
                  subtitle: Text(
                      '${r['source']} · ${listeningTime((r['listened_ms'] as num).toInt())}'),
                  onTap: () => openCatalog(
                      context,
                      CatalogEntry(
                          id: r['source_id'] as String,
                          name: name,
                          source:
                              SongSource.values.byName(r['source'] as String),
                          kind: CatalogKind.artists)));
            }),
          const SectionHeader('Top Genres',
              subtitle:
                  'Verified local catalog only; genre totals may overlap'),
          for (final r in s.genres)
            ListTile(
                title: Text(r['name'] as String),
                trailing:
                    Text(listeningTime((r['listened_ms'] as num).toInt()))),
          if (s.genres.isEmpty)
            const Text('No verified genre data for this range.')
        ]
      ]));
}

class ListeningBars extends StatelessWidget {
  final List<Map<String, dynamic>> days;
  const ListeningBars({super.key, required this.days});
  @override
  Widget build(BuildContext context) {
    final max = days.fold<double>(
        1,
        (m, d) => (d['listened_ms'] as num) > m
            ? (d['listened_ms'] as num).toDouble()
            : m);
    return Column(children: [
      for (final day in days)
        Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Semantics(
                label:
                    '${day['day']}: ${listeningTime((day['listened_ms'] as num).toInt())}',
                child: Row(children: [
                  SizedBox(
                      width: 88,
                      child: Text(day['day'].toString().substring(5))),
                  Expanded(
                      child: ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                              value: (day['listened_ms'] as num) / max,
                              minHeight: 10,
                              backgroundColor: Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHighest))),
                  const SizedBox(width: 12),
                  SizedBox(
                      width: 62,
                      child: Text(
                          listeningTime((day['listened_ms'] as num).toInt()),
                          style: Theme.of(context).textTheme.bodySmall))
                ])))
    ]);
  }
}

class ListeningHome extends StatefulWidget {
  final List<SongEntity> candidates;
  const ListeningHome({super.key, required this.candidates});
  @override
  State<ListeningHome> createState() => _ListeningHomeState();
}

class _ListeningHomeState extends State<ListeningHome> with RouteAware {
  PageRoute<dynamic>? observed;
  StreamSubscription<FavoritesState>? favoritesChanges;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute && observed != route) {
      if (observed != null) playbackRouteObserver.unsubscribe(this);
      observed = route;
      playbackRouteObserver.subscribe(this, route);
    }
  }

  @override
  void didPopNext() {
    load();
  }

  late final repo = sl<ListeningRepository>();
  List<ListeningEntry> recent = [];
  String? error;
  bool loading = true;
  int ticket = 0;
  StreamSubscription<String?>? auth;
  @override
  void initState() {
    super.initState();
    if (sl.isRegistered<FavoritesCubit>()) {
      favoritesChanges = sl<FavoritesCubit>().stream.listen((_) {
        if (mounted) setState(() {});
      });
    }
    auth = repo.userChanges.listen((_) {
      setState(() {
        recent = [];
        error = null;
        loading = true;
      });
      load();
    });
    load();
  }

  @override
  void dispose() {
    playbackRouteObserver.unsubscribe(this);
    unawaited(favoritesChanges?.cancel());
    ++ticket;
    unawaited(auth?.cancel());
    super.dispose();
  }

  Future<void> load() async {
    final n = ++ticket;
    final result = await repo.history(recent: true);
    if (!mounted || n != ticket) return;
    setState(() {
      loading = false;
      result.fold((e) {
        error = e;
        recent = [];
      }, (p) {
        error = p.warning;
        recent = p.entries;
      });
    });
  }

  Widget _cards(List<SongEntity> songs) => SizedBox(
      height: 288,
      child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: songs.length,
          separatorBuilder: (_, i) => const SizedBox(width: 12),
          itemBuilder: (context, i) => SizedBox(
              width: 160,
              child: MusicCard(
                  title: songs[i].title,
                  subtitle: songs[i].artist,
                  image: songs[i].coverUrl,
                  menu: SongQueueMenu(song: songs[i], contextQueue: songs),
                  footer: SongAttribution(song: songs[i], compact: true),
                  onPlay: songs[i].available
                      ? () => sl<SongPlayerCubit>().selectSong(songs[i],
                          contextQueue: songs, autoPlay: true)
                      : null,
                  onTap: songs[i].available
                      ? () => openListening(context,
                          SongPlayerPage(songEntity: songs[i], queue: songs))
                      : null))));
  @override
  Widget build(BuildContext context) {
    final favorites = sl.isRegistered<FavoritesCubit>()
        ? sl<FavoritesCubit>().state.keys
        : <String>{};
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SectionHeader('Recently Played',
          subtitle: 'Your recent listening sessions',
          onSeeAll: () => openListening(context, const ListeningHistoryPage())),
      if (loading) const LoadingSkeleton(count: 1),
      if (error != null)
        Text(error!, style: Theme.of(context).textTheme.bodySmall),
      if (!loading && recent.isEmpty)
        const MusicEmptyState(
            title: 'Make a little listening history',
            message:
                'Opt in from History or Settings. Your music keeps playing either way.',
            icon: Icons.history),
      if (recent.isNotEmpty) _cards(recent.take(4).map((e) => e.song).toList()),
      SectionHeader('Made for You',
          subtitle: recent.isEmpty
              ? 'Explore something new · real catalog, no listening data yet'
              : 'Based on your favorites and recent artist identities'),
      if (widget.candidates.isNotEmpty)
        _cards(personalize(widget.candidates, recent, favorites))
      else
        const MusicEmptyState(
            title: 'Waiting for the music',
            message: 'Recommendations use the catalog already loaded on Home.'),
    ]);
  }
}
