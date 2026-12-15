import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:spotify/presentation/admin/admin_song_table.dart';
import 'package:spotify/data/models/song_model.dart';
import 'package:spotify/data/services/admin_workspace_service.dart';
import 'package:spotify/domain/entities/catalog.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:spotify/domain/usecases/admin/delete_song_usecase.dart';
import 'package:spotify/presentation/catalog/catalog_admin.dart';
import 'package:spotify/presentation/home/pages/home.dart';
import 'package:spotify/presentation/listening/listening_pages.dart';
import 'package:spotify/presentation/shell/application_frame.dart';
import 'package:spotify/presentation/song_player/bloc/song_player_cubit.dart';
import 'package:spotify/presentation/song_player/pages/song_player.dart';
import 'package:spotify/presentation/library/library_cubit.dart';
import 'package:spotify/presentation/library/library_pages.dart';
import 'package:spotify/presentation/auth/pages/signup_or_siginin.dart';
import 'package:spotify/presentation/choose_mode/bloc/theme_cubit.dart';
import 'package:spotify/service_locator.dart';
import 'package:spotify/shared/widgets/music_ui.dart';
import 'add_edit_song.dart';

class AdminWorkspace extends StatefulWidget {
  final int initialSection;
  const AdminWorkspace({super.key, this.initialSection = 0});
  @override
  State<AdminWorkspace> createState() => _AdminWorkspaceState();
}

class _AdminWorkspaceState extends State<AdminWorkspace> {
  final search = TextEditingController(), folder = TextEditingController();
  late final service = sl<AdminWorkspaceService>();
  final sections = const [
    'Overview',
    'Songs',
    'Artists',
    'Albums',
    'Genres',
    'Add song',
    'Media Management',
    'Analytics',
    'System Health',
    'Playlists'
  ];
  int selected = 0, offset = 0, generation = 0;
  String sort = 'newest', bucket = 'songs';
  CatalogEntry? artist, album, genre;
  bool loading = true, more = false, busy = false;
  String? error;
  Map<String, dynamic> summary = {};
  List<Map<String, dynamic>> rows = [];
  @override
  void initState() {
    super.initState();
    selected = widget.initialSection;
    markAppSurface('admin');
    load();
  }

  @override
  void dispose() {
    generation++;
    search.dispose();
    folder.dispose();
    super.dispose();
  }

  String friendly(Object e) => e is StateError
      ? e.message.toString()
      : 'Request failed. Check connection and permissions, then refresh.';
  Future<void> load() async {
    final version = ++generation, owner = service.owner;
    setState(() {
      loading = true;
      error = null;
      rows = [];
    });
    try {
      Map<String, dynamic> data = {};
      List<Map<String, dynamic>> items = [];
      if (selected == 0) {
        data = await service.overview();
        final songs = await service.songs();
        items = List<Map<String, dynamic>>.from(songs['rows']);
      }
      if (selected == 1) {
        data = await service.songs(
            term: search.text.trim(),
            offset: offset,
            sort: sort,
            artist: artist?.id,
            album: album?.id,
            genre: genre?.id);
        items = List<Map<String, dynamic>>.from(data['rows']);
      }
      if (selected == 5) {
        data = await service.songs(
            term: search.text.trim(), offset: offset, sort: sort);
        items = List<Map<String, dynamic>>.from(data['rows']);
      }
      if (selected == 6) {
        items = await service.media(bucket, folder.text.trim(), offset);
        data = {'has_more': items.length > 25};
        items = items.take(25).toList();
      }
      if (selected == 8) {
        data = {
          'Auth / Admin':
              await service.authorized() ? 'Available' : 'Unavailable',
          'Database schema 010': 'Not checked',
          'Storage': 'Not checked',
          'Edge Function / Jamendo':
              'Not checked — no automatic metadata request'
        };
        try {
          await service.overview();
          data['Database schema 010'] = 'Available';
        } catch (e) {
          data['Database schema 010'] = friendly(e);
        }
      }
      if (selected == 9 && sl.isRegistered<LibraryCubit>()) {
        await sl<LibraryCubit>().load();
      }
      if (!mounted || version != generation || service.owner != owner) return;
      setState(() {
        summary = data;
        rows = items;
        more = data['has_more'] == true;
        loading = false;
      });
    } catch (e) {
      if (mounted && version == generation && service.owner == owner) {
        setState(() {
          error = friendly(e);
          loading = false;
        });
      }
    }
  }

  void select(int i) {
    if (busy) return;
    setState(() {
      selected = i;
      offset = 0;
    });
    load();
  }

  Future<void> edit([SongEntity? song]) async {
    final saved = await Navigator.push<bool>(context,
        MaterialPageRoute(builder: (_) => AddEditSongPage(song: song)));
    if (mounted && saved == true) load();
  }

  Future<void> remove(SongEntity song) async {
    if (busy) return;
    final yes = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
                title: const Text('Delete native song?'),
                content: Text(
                    '“${song.title}” will leave the catalog. Favorites and playlist references follow existing database rules. History identity and Storage files are retained.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c, false),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: const Text('Delete song'))
                ]));
    if (yes != true || !mounted) return;
    setState(() => busy = true);
    final result = await sl<DeleteSongUseCase>().call(params: song.songId);
    if (!mounted) return;
    setState(() => busy = false);
    result.fold(
        (e) => ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString()))),
        (_) => load());
  }

  Future<void> filter(CatalogKind kind) async {
    final value = await pickCatalog(context, kind);
    if (!mounted || value == null) return;
    setState(() {
      if (kind == CatalogKind.artists) {
        artist = value;
      } else if (kind == CatalogKind.albums) {
        album = value;
      } else {
        genre = value;
      }
      offset = 0;
    });
    load();
  }

  Widget nav({bool drawer = false}) => SizedBox(
      width: 236,
      child: SafeArea(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Padding(
            padding: EdgeInsets.all(24),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              MusicWordmark(),
              SizedBox(height: 8),
              Text('CONTENT STUDIO',
                  style: TextStyle(fontSize: 11, letterSpacing: 2))
            ])),
        Expanded(
            child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
              for (final i in [5, 9])
                Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Material(
                        color: Colors.transparent,
                        child: ListTile(
                            selected: selected == i,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                            selectedTileColor: Theme.of(context)
                                .colorScheme
                                .primary
                                .withValues(alpha: .14),
                            leading: Icon(i == 5
                                ? Icons.cloud_upload_outlined
                                : Icons.queue_music_outlined),
                            title: Text(sections[i],
                                style: const TextStyle(fontSize: 13)),
                            onTap: () {
                              if (drawer) Navigator.pop(context);
                              select(i);
                            }))),
            ])),
        Padding(
            padding: const EdgeInsets.all(16),
            child: Text('Add licensed songs\nManage this account’s playlists.',
                style: Theme.of(context).textTheme.bodySmall))
      ])));
  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1024;
    final body = Scaffold(
        drawer: wide ? null : Drawer(child: nav(drawer: true)),
        appBar: AppBar(title: Text(sections[selected]), actions: [
          IconButton(
              tooltip: 'Refresh',
              onPressed: loading ? null : load,
              icon: const Icon(Icons.refresh)),
          PopupMenuButton<String>(
              tooltip: 'Workspace account',
              onSelected: (v) async {
                if (v == 'music') {
                  markAppSurface('music');
                  Navigator.pushReplacement(context,
                      MaterialPageRoute(builder: (_) => const HomePage()));
                }
                if (v.startsWith('theme:')) {
                  context.read<ThemeCubit>().updateTheme(
                      ThemeMode.values[int.parse(v.split(':').last)]);
                }
                if (v == 'logout') {
                  await service.logout();
                  if (!context.mounted) return;
                  markAppSurface('auth');
                  Navigator.pushAndRemoveUntil(
                      context,
                      MaterialPageRoute(
                          settings: const RouteSettings(name: 'auth'),
                          builder: (_) => const SignupOrSigninPage()),
                      (_) => false);
                }
              },
              itemBuilder: (_) => const [
                    PopupMenuItem(value: 'music', child: Text('Back to music')),
                    PopupMenuItem(value: 'logout', child: Text('Log out')),
                    PopupMenuItem(
                        value: 'theme:0', child: Text('System theme')),
                    PopupMenuItem(value: 'theme:1', child: Text('Light theme')),
                    PopupMenuItem(value: 'theme:2', child: Text('Dark theme'))
                  ])
        ]),
        body: selected == 9
            ? const _AdminPlaylistsPanel()
            : selected >= 2 && selected <= 4
                ? CatalogAdminList(
                    key: ValueKey(selected),
                    kind: CatalogKind.values[selected - 1])
                : selected == 7
                    ? const ListeningStatsPage(charts: true, initialLocal: true)
                    : RefreshIndicator(
                        onRefresh: load,
                        child: ListView(padding: Ui.page(context), children: [
                          if (error != null)
                            MusicErrorState(message: error!, retry: load)
                          else if (loading)
                            const Center(child: CircularProgressIndicator())
                          else
                            ...content()
                        ])));
    return wide
        ? Material(child: Row(children: [nav(), Expanded(child: body)]))
        : body;
  }

  List<Widget> content() {
    if (selected == 8) {
      return [
        const SectionHeader('System checks',
            subtitle: 'Point-in-time checks. No uptime or credential output.'),
        for (final e in summary.entries)
          Card(
              child:
                  ListTile(title: Text(e.key), subtitle: Text('${e.value}'))),
        FilledButton.tonal(
            onPressed: () async {
              try {
                await service.media('songs', '', 0);
                if (mounted) {
                  setState(
                      () => summary['Storage'] = 'Available — songs list only');
                }
              } catch (_) {
                if (mounted) setState(() => summary['Storage'] = 'Unavailable');
              }
            },
            child: const Text('Check songs Storage'))
      ];
    }
    if (selected == 5) {
      return [
        const SectionHeader('Uploaded songs',
            subtitle:
                'Preview, edit, or remove your native tracks. Jamendo catalog stays separate.'),
        Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                  width: 320,
                  child: TextField(
                      controller: search,
                      maxLength: 120,
                      decoration: InputDecoration(
                          labelText: 'Search title or artist',
                          suffixIcon: IconButton(
                              tooltip: 'Search',
                              onPressed: () {
                                offset = 0;
                                load();
                              },
                              icon: const Icon(Icons.search))),
                      onSubmitted: (_) {
                        offset = 0;
                        load();
                      })),
              DropdownButton<String>(
                  value: sort,
                  items: const [
                    DropdownMenuItem(
                        value: 'newest', child: Text('Newest added')),
                    DropdownMenuItem(value: 'title', child: Text('Title A–Z')),
                    DropdownMenuItem(
                        value: 'release', child: Text('Release date'))
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    sort = value;
                    offset = 0;
                    load();
                  }),
              FilledButton.icon(
                  onPressed: () => edit(),
                  icon: const Icon(Icons.upload),
                  label: const Text('Add song'))
            ]),
        const SizedBox(height: 16),
        if (rows.isEmpty)
          MusicEmptyState(
              icon: Icons.library_music_outlined,
              title: 'No uploaded songs yet',
              message: 'Add a licensed native track to your catalog.',
              action: 'Add song',
              onAction: () => edit()),
        if (rows.isNotEmpty)
          LayoutBuilder(
              builder: (context, c) => c.maxWidth >= 1000
                  ? AdminSongTable(
                      rows: rows,
                      busy: busy,
                      action: (v, song) {
                        if (v == 'edit') edit(song);
                        if (v == 'delete') remove(song);
                        if (v == 'preview') preview(song);
                      })
                  : Column(children: [for (final row in rows) songRow(row)])),
        pager()
      ];
    }
    if (selected == 9) return const [];
    if (selected == 6) {
      return [
        const SectionHeader('Storage explorer',
            subtitle:
                'Read-only. A missing reference on this page does not prove a file is orphaned.'),
        Wrap(spacing: 8, children: [
          for (final b in ['songs', 'song-covers', 'lyrics'])
            ChoiceChip(
                label: Text(b),
                selected: bucket == b,
                onSelected: (_) {
                  bucket = b;
                  offset = 0;
                  load();
                })
        ]),
        TextField(
            controller: folder,
            decoration:
                const InputDecoration(labelText: 'Folder path (blank = root)'),
            onSubmitted: (_) {
              offset = 0;
              load();
            }),
        for (final row in rows)
          Card(
              child: ListTile(
                  leading: Icon(row['id'] == null
                      ? Icons.folder
                      : Icons.insert_drive_file_outlined),
                  title: Text('${row['name']}'),
                  subtitle: Text(row['id'] == null
                      ? 'Folder'
                      : '${row['metadata']?['mimetype'] ?? 'Unknown type'} · ${row['metadata']?['size'] ?? '?'} bytes'),
                  onTap: row['id'] == null
                      ? () {
                          folder.text = [folder.text, row['name']]
                              .where((s) => s.toString().isNotEmpty)
                              .join('/');
                          offset = 0;
                          load();
                        }
                      : null)),
        if (rows.isEmpty) const Text('No files in this folder.'),
        pager()
      ];
    }
    return [
      if (selected == 0) ...[
        const MusicHero(
            eyebrow: 'YOUR MUSIC, WELL ORGANIZED',
            title: 'A home for every release.',
            description:
                'Manage your native catalog with care. Upload, refine and prepare your next listening experience.'),
        const SizedBox(height: 24),
        LayoutBuilder(
            builder: (context, c) =>
                Wrap(spacing: 12, runSpacing: 12, children: [
                  for (final key in [
                    'songs',
                    'artists',
                    'albums',
                    'genres',
                    'added_30_days'
                  ])
                    SizedBox(
                        width: c.maxWidth < 500
                            ? (c.maxWidth - 12) / 2
                            : (c.maxWidth - 48) / 5,
                        child: Card(
                            child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(key.replaceAll('_', ' ')),
                                      const SizedBox(height: 12),
                                      Text('${summary[key] ?? '—'}',
                                          style: Theme.of(context)
                                              .textTheme
                                              .headlineMedium)
                                    ]))))
                ])),
        const SizedBox(height: 24),
        Wrap(spacing: 12, runSpacing: 8, children: [
          FilledButton.icon(
              onPressed: () => edit(),
              icon: const Icon(Icons.add),
              label: const Text('Upload new song')),
          OutlinedButton(
              onPressed: () => select(2), child: const Text('Manage artists')),
          OutlinedButton(
              onPressed: () => select(3), child: const Text('Manage albums'))
        ]),
        const SizedBox(height: 24),
        const SectionHeader('Genre distribution',
            subtitle: 'A song can belong to several genres.'),
        for (final g in (summary['distribution'] as List? ?? []))
          ListTile(
              title: Text('${g['name']}'), trailing: Text('${g['songs']}')),
        const SizedBox(height: 24),
        const SectionHeader('Recently added songs')
      ] else ...[
        const SectionHeader('Your native tracks',
            subtitle:
                'Search, refine and manage. Jamendo catalog stays outside this workspace.'),
        const SizedBox(height: 16),
        TextField(
            controller: search,
            maxLength: 120,
            decoration: InputDecoration(
                labelText: 'Search title or artist',
                suffixIcon: IconButton(
                    tooltip: 'Search',
                    onPressed: () {
                      offset = 0;
                      load();
                    },
                    icon: const Icon(Icons.search))),
            onSubmitted: (_) {
              offset = 0;
              load();
            }),
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton(
              onPressed: () => filter(CatalogKind.artists),
              child: Text(artist?.name ?? 'Artist')),
          OutlinedButton(
              onPressed: () => filter(CatalogKind.albums),
              child: Text(album?.name ?? 'Album')),
          OutlinedButton(
              onPressed: () => filter(CatalogKind.genres),
              child: Text(genre?.name ?? 'Genre')),
          TextButton(
              onPressed: () {
                artist = null;
                album = null;
                genre = null;
                offset = 0;
                load();
              },
              child: const Text('Clear filters')),
          DropdownButton<String>(
              value: sort,
              items: const [
                DropdownMenuItem(value: 'newest', child: Text('Newest added')),
                DropdownMenuItem(value: 'title', child: Text('Title A–Z')),
                DropdownMenuItem(value: 'release', child: Text('Release date'))
              ],
              onChanged: (s) {
                sort = s!;
                offset = 0;
                load();
              }),
          FilledButton.icon(
              onPressed: () => edit(),
              icon: const Icon(Icons.add),
              label: const Text('Upload'))
        ]),
        const SizedBox(height: 16)
      ],
      if (rows.isEmpty)
        const MusicEmptyState(
            icon: Icons.library_music_outlined,
            title: 'Your catalog starts here',
            message:
                'Create an artist, then upload a track you have permission to share.'),
      LayoutBuilder(
          builder: (context, c) => c.maxWidth >= 1000
              ? AdminSongTable(
                  rows: rows,
                  busy: busy,
                  action: (v, song) {
                    if (v == 'edit') edit(song);
                    if (v == 'delete') remove(song);
                    if (v == 'preview') preview(song);
                  })
              : Column(children: [for (final row in rows) songRow(row)])),
      if (selected == 1) pager()
    ];
  }

  Widget songRow(Map<String, dynamic> row) {
    final song = SongModel.fromJson(row).toEntity();
    final issues = [
      if (song.coverUrl?.isNotEmpty != true) 'No cover',
      if (song.lyricsUrl?.isNotEmpty != true) 'No lyrics',
      if (song.artistId == null) 'Legacy artist'
    ];
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              MusicArtwork(url: song.coverUrl, seed: song.title, size: 48),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(song.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text('${song.artist} · ${song.album ?? 'No album'}',
                        maxLines: 2, overflow: TextOverflow.ellipsis),
                    Text(
                        '${(row['genres'] as List? ?? []).join(', ')} · ${song.duration.toInt() ~/ 60}:${(song.duration.toInt() % 60).toString().padLeft(2, '0')} · ${song.releaseDate.toIso8601String().substring(0, 10)}',
                        style: Theme.of(context).textTheme.bodySmall),
                    if (issues.isNotEmpty)
                      Text(issues.join(' · '),
                          style: Theme.of(context).textTheme.bodySmall)
                  ])),
              PopupMenuButton<String>(
                  tooltip: 'Song actions',
                  enabled: !busy,
                  onSelected: (v) async {
                    if (v == 'edit') edit(song);
                    if (v == 'delete') remove(song);
                    if (v == 'preview') {
                      await sl<SongPlayerCubit>()
                          .selectSong(song, autoPlay: true);
                      if (mounted) {
                        Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => SongPlayerPage(
                                    songEntity: song, resumeOnly: true)));
                      }
                    }
                  },
                  itemBuilder: (_) => const [
                        PopupMenuItem(
                            value: 'preview',
                            child: Text('Preview in global player')),
                        PopupMenuItem(value: 'edit', child: Text('Edit')),
                        PopupMenuItem(value: 'delete', child: Text('Delete'))
                      ])
            ])));
  }

  Future<void> preview(SongEntity song) async {
    await sl<SongPlayerCubit>().selectSong(song, autoPlay: true);
    if (mounted) {
      Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) =>
                  SongPlayerPage(songEntity: song, resumeOnly: true)));
    }
  }

  Widget pager() => Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Wrap(
          spacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton(
                onPressed: offset == 0
                    ? null
                    : () {
                        offset = (offset - 25).clamp(0, 100000);
                        load();
                      },
                child: const Text('Previous')),
            Text('Page ${offset ~/ 25 + 1}'),
            OutlinedButton(
                onPressed: more
                    ? () {
                        offset += 25;
                        load();
                      }
                    : null,
                child: const Text('Next'))
          ]));
}

class _AdminPlaylistsPanel extends StatelessWidget {
  const _AdminPlaylistsPanel();

  @override
  Widget build(BuildContext context) {
    if (!sl.isRegistered<LibraryCubit>()) {
      return const Center(child: Text('Playlist library is unavailable.'));
    }
    final library = sl<LibraryCubit>();
    return BlocBuilder<LibraryCubit, LibraryState>(
        bloc: library,
        builder: (context, state) {
          if (state.owner == null || state.owner != library.repository.userId) {
            return const Center(child: Text('Sign in to manage playlists.'));
          }
          return RefreshIndicator(
              onRefresh: () => library.load(),
              child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: Ui.page(context),
                  children: [
                    const SectionHeader('Playlists',
                        subtitle:
                            'Create and organize playlists for this Admin account.'),
                    const SizedBox(height: 16),
                    Align(
                        alignment: Alignment.centerLeft,
                        child: FilledButton.icon(
                            onPressed: state.busy
                                ? null
                                : () => editPlaylist(context, library),
                            icon: const Icon(Icons.add),
                            label: const Text('Create playlist'))),
                    if (state.loading) const LoadingSkeleton(count: 2),
                    if (state.error != null)
                      MusicErrorState(
                          message: state.error!, retry: () => library.load()),
                    if (!state.loading &&
                        state.error == null &&
                        state.playlists.isEmpty)
                      const MusicEmptyState(
                          title: 'No playlists yet',
                          message:
                              'Create a playlist, then add songs from the music library.'),
                    for (final playlist in state.playlists)
                      Card(
                          child: ListTile(
                              leading: const Icon(Icons.queue_music),
                              title: Text(playlist.name),
                              subtitle: Text('${playlist.count} songs'),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) => PlaylistDetailPage(
                                          id: playlist.id))))),
                    if (state.hasMore)
                      TextButton(
                          onPressed: state.loading
                              ? null
                              : () => library.load(more: true),
                          child: const Text('Load more'))
                  ]));
        });
  }
}
