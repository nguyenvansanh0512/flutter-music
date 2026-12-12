import 'package:spotify/shared/widgets/music_ui.dart';
import 'package:spotify/presentation/admin/admin_gate.dart';
import 'package:spotify/data/services/admin_workspace_service.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:spotify/domain/entities/catalog.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:spotify/domain/repositories/catalog_repository.dart';
import 'package:spotify/service_locator.dart';
import 'catalog_cubit.dart';
import 'catalog_pages.dart';

Future<CatalogEntry?> pickCatalog(BuildContext context, CatalogKind kind,
        {String? artistId}) =>
    showDialog<CatalogEntry>(
        context: context,
        builder: (_) =>
            CatalogAdminList(kind: kind, artistId: artistId, picker: true));

class CatalogAdminPage extends StatelessWidget {
  const CatalogAdminPage({super.key});
  @override
  Widget build(BuildContext context) => AdminGate(
      child: DefaultTabController(
          length: 3,
          child: Scaffold(
              appBar: AppBar(
                  title: const Text('Local catalog'),
                  bottom: const TabBar(tabs: [
                    Tab(text: 'Artists'),
                    Tab(text: 'Albums'),
                    Tab(text: 'Genres')
                  ])),
              body: const TabBarView(children: [
                CatalogAdminList(kind: CatalogKind.artists),
                CatalogAdminList(kind: CatalogKind.albums),
                CatalogAdminList(kind: CatalogKind.genres)
              ]))));
}

class CatalogAdminList extends StatefulWidget {
  final CatalogKind kind;
  final String? artistId;
  final bool picker;
  const CatalogAdminList(
      {super.key, required this.kind, this.artistId, this.picker = false});
  @override
  State<CatalogAdminList> createState() => CatalogAdminListState();
}

class CatalogAdminListState extends State<CatalogAdminList> {
  late final cubit = CatalogCubit(
      sl<CatalogRepository>(),
      CatalogQuery(
          kind: widget.kind, artistId: widget.artistId, mode: 'manage'));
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

  Future<void> edit([CatalogEntry? entry]) async {
    await showDialog<void>(
        context: context,
        builder: (_) => _CatalogEditor(kind: widget.kind, entry: entry));
    if (mounted) await cubit.load();
  }

  Future<void> remove(CatalogEntry entry) async {
    final yes = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
                title: Text('Delete ${widget.kind.name}?'),
                content: Text(
                    'Remove “${entry.name}”? Songs and media are kept. Artist/album links become empty; genre links are removed. Exact relationship counts have not been checked.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c, false),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: const Text('Delete'))
                ]));
    if (yes != true || !mounted) return;
    try {
      await sl<AdminWorkspaceService>()
          .deleteCatalog(widget.kind.name, entry.id);
      if (mounted) await cubit.load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Delete failed. Check permissions and refresh before retrying.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = Column(mainAxisSize: MainAxisSize.min, children: [
      Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
              maxLength: 120,
              decoration: InputDecoration(
                  labelText: 'Search ${widget.kind.name}',
                  prefixIcon: const Icon(Icons.search)),
              onSubmitted: (term) {
                cubit.query = CatalogQuery(
                    kind: widget.kind,
                    artistId: widget.artistId,
                    mode: 'manage',
                    term: term);
                cubit.load();
              })),
      if (!widget.picker)
        FilledButton(onPressed: () => edit(), child: const Text('Create')),
      Expanded(
          child: BlocBuilder<CatalogCubit, CatalogState>(
              bloc: cubit,
              builder: (context, state) =>
                  ListView(padding: Ui.page(context), children: [
                    if (state.loading) const LinearProgressIndicator(),
                    if (state.error != null)
                      CatalogRetry(
                          error: state.error!, retry: () => cubit.load()),
                    for (final entry in state.page.entries)
                      ListTile(
                          leading: MusicArtwork(
                              url: entry.imageUrl,
                              seed: entry.name,
                              size: 48,
                              circle: entry.kind == CatalogKind.artists),
                          title: Text(entry.name),
                          subtitle: Text('Local catalog • ${entry.kind.name}'),
                          trailing: widget.picker
                              ? null
                              : PopupMenuButton<String>(
                                  tooltip: 'Catalog actions',
                                  onSelected: (value) => value == 'edit'
                                      ? edit(entry)
                                      : remove(entry),
                                  itemBuilder: (_) => const [
                                        PopupMenuItem(
                                            value: 'edit', child: Text('Edit')),
                                        PopupMenuItem(
                                            value: 'delete',
                                            child: Text('Delete'))
                                      ]),
                          onTap: () => widget.picker
                              ? Navigator.pop(context, entry)
                              : edit(entry)),
                    if (!state.loading &&
                        state.page.isEmpty &&
                        state.error == null)
                      const ListTile(
                          title: Text(
                              'No entries. Create catalog data in Admin first.')),
                    if (state.page.hasMore)
                      TextButton(
                          onPressed: state.loading
                              ? null
                              : () => cubit.load(more: true),
                          child: const Text('Load more')),
                  ]))),
    ]);
    return widget.picker
        ? AlertDialog(
            title: Text('Select ${widget.kind.name}'),
            content: SizedBox(width: 480, height: 360, child: content),
            actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'))
              ])
        : content;
  }
}

class _CatalogEditor extends StatefulWidget {
  final CatalogKind kind;
  final CatalogEntry? entry;
  const _CatalogEditor({required this.kind, this.entry});
  @override
  State<_CatalogEditor> createState() => _CatalogEditorState();
}

class _CatalogEditorState extends State<_CatalogEditor> {
  StreamSubscription<String?>? session;
  String? sessionOwner;
  @override
  void initState() {
    super.initState();
    if (sl.isRegistered<AdminWorkspaceService>()) {
      final api = sl<AdminWorkspaceService>();
      sessionOwner = api.owner;
      session = api.changes.listen((owner) {
        if (owner != sessionOwner && mounted) Navigator.pop(context);
      });
    }
  }

  late final name = TextEditingController(text: widget.entry?.name);
  late final description =
      TextEditingController(text: widget.entry?.description);
  late final date = TextEditingController(
      text: widget.entry?.releaseDate?.toIso8601String().substring(0, 10));
  late String? artistId = widget.entry?.artistId;
  late final artwork = TextEditingController(text: widget.entry?.imageUrl);
  bool saving = false;
  String? error;
  @override
  void dispose() {
    name.dispose();
    description.dispose();
    date.dispose();
    artwork.dispose();
    session?.cancel();
    super.dispose();
  }

  Future<void> save() async {
    if (saving) return;
    if (sl.isRegistered<AdminWorkspaceService>() &&
        sessionOwner != sl<AdminWorkspaceService>().owner) {
      return;
    }
    if (name.text.trim().isEmpty ||
        (artwork.text.isNotEmpty &&
            CatalogEntry.safeUrl(artwork.text.trim()) == null) ||
        (date.text.isNotEmpty &&
            (DateTime.tryParse(date.text) == null ||
                !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date.text)))) {
      setState(
          () => error = 'Enter a name and an optional valid date YYYY-MM-DD.');
      return;
    }
    setState(() => saving = true);
    final kind = widget.kind;
    final result = await sl<CatalogRepository>().save(
        kind,
        {
          kind == CatalogKind.albums ? 'title' : 'name': name.text.trim(),
          kind == CatalogKind.artists ? 'bio' : 'description':
              description.text.trim(),
          if (kind != CatalogKind.genres)
            kind == CatalogKind.artists ? 'image_url' : 'cover_url':
                artwork.text.trim().isEmpty ? null : artwork.text.trim(),
          if (kind == CatalogKind.albums) ...{
            'artist_id': artistId,
            'release_date': date.text.isEmpty ? null : date.text
          },
        },
        id: widget.entry?.id);
    if (!mounted) return;
    result.fold(
        (e) => setState(() {
              error = e;
              saving = false;
            }),
        (_) => Navigator.pop(context));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
          title: Text(
              '${widget.entry == null ? 'Create' : 'Edit'} ${widget.kind.name}'),
          content: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (widget.kind != CatalogKind.genres)
              TextField(
                  controller: artwork,
                  decoration: const InputDecoration(
                      labelText: 'Artwork HTTPS URL (optional)')),
            TextField(
                controller: name,
                maxLength: widget.kind == CatalogKind.albums
                    ? 200
                    : widget.kind == CatalogKind.artists
                        ? 120
                        : 100,
                decoration: const InputDecoration(labelText: 'Name')),
            TextField(
                controller: description,
                maxLines: 3,
                maxLength: widget.kind == CatalogKind.genres ? 2000 : 4000,
                decoration: InputDecoration(
                    labelText: widget.kind == CatalogKind.artists
                        ? 'Bio (optional, real data only)'
                        : 'Description (optional)')),
            if (widget.kind == CatalogKind.albums) ...[
              TextButton(
                  onPressed: saving
                      ? null
                      : () async {
                          final entry =
                              await pickCatalog(context, CatalogKind.artists);
                          if (entry != null && mounted) {
                            setState(() => artistId = entry.id);
                          }
                        },
                  child: Text(artistId == null ? 'Choose artist' : artistId!)),
              if (artistId != null)
                TextButton(
                    onPressed: () => setState(() => artistId = null),
                    child: const Text('Clear artist')),
              TextField(
                  controller: date,
                  decoration: const InputDecoration(
                      labelText: 'Release date YYYY-MM-DD (optional)')),
            ],
            if (error != null)
              Text(error!, style: const TextStyle(color: Colors.red)),
          ])),
          actions: [
            TextButton(
                onPressed: saving ? null : () => Navigator.pop(context),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: saving ? null : save,
                child: Text(saving ? 'Saving…' : 'Save'))
          ]);
}

class SongCatalogFields extends StatefulWidget {
  final SongEntity? song;
  final ValueChanged<SongCatalogSelection?> onChanged;
  final bool disabled;
  const SongCatalogFields(
      {super.key, this.song, required this.onChanged, this.disabled = false});
  @override
  State<SongCatalogFields> createState() => _SongCatalogFieldsState();
}

class _SongCatalogFieldsState extends State<SongCatalogFields> {
  CatalogEntry? artist, album;
  List<CatalogEntry> genres = [];
  late String? albumText = widget.song?.album;
  late final track =
      TextEditingController(text: widget.song?.trackNumber?.toString());
  String? error;
  bool loading = true;
  String? owner;
  StreamSubscription<AuthState>? auth;
  @override
  void initState() {
    super.initState();
    owner = Supabase.instance.client.auth.currentUser?.id;
    auth = Supabase.instance.client.auth.onAuthStateChange.listen((event) {
      if (event.session?.user.id != owner && mounted) {
        setState(() {
          artist = null;
          album = null;
          genres = [];
          albumText = null;
          error = 'Session changed. Reopen song editor.';
          loading = false;
        });
        widget.onChanged(const SongCatalogSelection(
            error: 'Session changed. Reopen editor.'));
      }
    });
    unawaited(load());
  }

  Future<void> load() async {
    try {
      final client = Supabase.instance.client;
      await client.from('genres').select('id').limit(1);
      final song = widget.song;
      if (song != null) {
        if (song.artistId != null) {
          artist = CatalogEntry(
              id: song.artistId!,
              name: song.artist,
              source: SongSource.supabase,
              kind: CatalogKind.artists);
        }
        if (song.albumId != null) {
          album = CatalogEntry(
              id: song.albumId!,
              name: song.album ?? 'Album',
              source: SongSource.supabase,
              kind: CatalogKind.albums,
              artistId: song.artistId);
        }
        final rows = await client
            .from('song_genres')
            .select('genre:genres(*)')
            .eq('song_id', song.songId);
        genres = rows
            .map((r) => CatalogEntry.fromJson(
                Map<String, dynamic>.from(r['genre'] as Map),
                SongSource.supabase,
                CatalogKind.genres))
            .toList();
      }
      if (!mounted || owner != client.auth.currentUser?.id) return;
      setState(() => loading = false);
      publish(false);
    } catch (_) {
      if (mounted) {
        setState(() {
          loading = false;
          error =
              'Catalog selection requires migration 007. Legacy song fields remain usable.';
        });
        widget.onChanged(null);
      }
    }
  }

  void publish(bool edited) {
    final value = int.tryParse(track.text);
    widget.onChanged(SongCatalogSelection(
        artist: artist,
        album: album,
        genres: List.unmodifiable(genres),
        albumText: albumText,
        trackNumber: value,
        edited: edited,
        error: track.text.isNotEmpty && (value == null || value <= 0)
            ? 'Track number must be a positive integer.'
            : null));
  }

  @override
  void dispose() {
    unawaited(auth?.cancel());
    track.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: Ui.page(context),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Local catalog relations'),
            if (loading) const LinearProgressIndicator(),
            if (error != null) Text(error!),
            if (!loading && error == null) ...[
              Wrap(spacing: 8, children: [
                TextButton(
                    onPressed: widget.disabled
                        ? null
                        : () async {
                            final entry =
                                await pickCatalog(context, CatalogKind.artists);
                            if (entry != null && mounted) {
                              setState(() {
                                artist = entry;
                                album = null;
                                albumText = null;
                              });
                              publish(true);
                            }
                          },
                    child: Text(artist?.name ?? 'Choose artist')),
                TextButton(
                    onPressed: widget.disabled
                        ? null
                        : () async {
                            final entry = await pickCatalog(
                                context, CatalogKind.albums,
                                artistId: artist?.id);
                            if (entry != null && mounted) {
                              CatalogEntry? selectedArtist = artist;
                              if (entry.artistId != null &&
                                  artist?.id != entry.artistId) {
                                final result = await sl<CatalogRepository>()
                                    .load(CatalogQuery(
                                        kind: CatalogKind.artists,
                                        id: entry.artistId));
                                selectedArtist = result.fold((_) => null,
                                    (page) => page.entries.firstOrNull);
                              }
                              if (!mounted) return;
                              setState(() {
                                album = entry;
                                albumText = entry.name;
                                artist = selectedArtist;
                              });
                              publish(true);
                            }
                          },
                    child: Text(album?.name ?? 'Choose album')),
                TextButton(
                    onPressed: widget.disabled
                        ? null
                        : () {
                            setState(() {
                              artist = null;
                              album = null;
                              albumText = null;
                            });
                            publish(true);
                          },
                    child: const Text('Clear relations')),
                TextButton(
                    onPressed: widget.disabled
                        ? null
                        : () async {
                            final entry =
                                await pickCatalog(context, CatalogKind.genres);
                            if (entry != null &&
                                mounted &&
                                !genres.any((g) => g.id == entry.id) &&
                                genres.length < 50) {
                              setState(() => genres = [...genres, entry]);
                              publish(true);
                            }
                          },
                    child: const Text('Add genre')),
              ]),
              Wrap(spacing: 8, children: [
                for (final genre in genres)
                  InputChip(
                      label: Text(genre.name),
                      onDeleted: widget.disabled
                          ? null
                          : () {
                              setState(() =>
                                  genres.removeWhere((g) => g.id == genre.id));
                              publish(true);
                            })
              ]),
              TextField(
                  controller: track,
                  enabled: !widget.disabled,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: 'Track number (optional)'),
                  onChanged: (_) => publish(true)),
            ],
          ])));
}
