import 'package:spotify/presentation/listening/listening_pages.dart';
import 'package:spotify/presentation/catalog/music_catalog_views.dart';
import 'package:spotify/shared/widgets/music_ui.dart';
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:dartz/dartz.dart' show Either;
import 'package:spotify/domain/entities/music_playlist.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:spotify/domain/usecases/playlist_actions.dart';
import 'package:spotify/presentation/profile/pages/profile.dart';
import 'package:spotify/presentation/song_player/bloc/song_player_cubit.dart';
import 'package:spotify/service_locator.dart';
import 'library_cubit.dart';

void _message(BuildContext context, String text) {
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }
}

void _result(
        BuildContext context, Either<String, dynamic> result, String success) =>
    result.fold((e) => _message(context, e), (_) => _message(context, success));

Future<MusicPlaylist?> editPlaylist(BuildContext context, LibraryCubit library,
        {MusicPlaylist? playlist}) =>
    musicDialog<MusicPlaylist>(
        context, _PlaylistEditor(library: library, playlist: playlist));

class _PlaylistEditor extends StatefulWidget {
  final LibraryCubit library;
  final MusicPlaylist? playlist;
  const _PlaylistEditor({required this.library, this.playlist});
  @override
  State<_PlaylistEditor> createState() => _PlaylistEditorState();
}

class _PlaylistEditorState extends State<_PlaylistEditor> {
  late final name = TextEditingController(text: widget.playlist?.name);
  late final description =
      TextEditingController(text: widget.playlist?.description);
  bool saving = false;
  bool sessionChanged = false;
  String? owner;
  StreamSubscription<String?>? auth;
  String? error;
  @override
  void initState() {
    super.initState();
    owner = widget.library.repository.userId;
    auth = widget.library.repository.userChanges.listen((user) {
      if (user != owner && mounted) {
        name.clear();
        description.clear();
        setState(() {
          sessionChanged = true;
          error = 'Session changed. Close and reopen this dialog.';
        });
      }
    });
  }

  @override
  void dispose() {
    unawaited(auth?.cancel());
    name.dispose();
    description.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (sessionChanged || owner != widget.library.repository.userId) return;
    final validation = PlaylistActions.validate(name.text, description.text);
    if (validation != null) {
      setState(() => error = validation);
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    final playlist = widget.playlist;
    if (playlist == null) {
      final result = await widget.library.create(name.text, description.text);
      if (!mounted) return;
      result.fold(
          (e) => setState(() {
                saving = false;
                error = e;
              }),
          (value) => Navigator.pop(context, value));
    } else {
      final result =
          await widget.library.update(playlist.id, name.text, description.text);
      if (!mounted) return;
      result.fold(
          (e) => setState(() {
                saving = false;
                error = e;
              }),
          (_) => Navigator.pop(context, playlist));
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.playlist == null ? 'Create playlist' : 'Edit playlist';
    final fields = Column(mainAxisSize: MainAxisSize.min, children: [
      TextField(
          controller: name,
          enabled: !saving && !sessionChanged,
          maxLength: 100,
          decoration: const InputDecoration(labelText: 'Name')),
      const SizedBox(height: 16),
      TextField(
          controller: description,
          enabled: !saving && !sessionChanged,
          maxLength: 1000,
          maxLines: 3,
          decoration:
              const InputDecoration(labelText: 'Description (optional)')),
      if (error != null)
        Text(error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error)),
    ]);
    final actions = [
      TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel')),
      MusicButton(
          label: saving ? 'Saving…' : 'Save',
          busy: saving,
          onPressed: sessionChanged ? null : save)
    ];
    if (MediaQuery.sizeOf(context).width < 600) {
      return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 24),
                fields,
                const SizedBox(height: 20),
                Row(mainAxisAlignment: MainAxisAlignment.end, children: actions)
              ]));
    }
    return AlertDialog(
        title: Text(title),
        content:
            SizedBox(width: 420, child: SingleChildScrollView(child: fields)),
        actions: actions);
  }
}

class YourLibraryPage extends StatefulWidget {
  const YourLibraryPage({super.key});
  @override
  State<YourLibraryPage> createState() => _YourLibraryPageState();
}

class _YourLibraryPageState extends State<YourLibraryPage> {
  late final library = sl<LibraryCubit>();
  late final search = TextEditingController(text: library.search);
  @override
  void initState() {
    super.initState();
    unawaited(library.load());
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Your Library'), actions: [
        MusicIconButton(
            label: 'Listening History',
            icon: Icons.history,
            onPressed: () =>
                openListening(context, const ListeningHistoryPage())),
        IconButton(
            tooltip: 'Refresh library',
            onPressed: () => library.load(),
            icon: const Icon(Icons.refresh))
      ]),
      body: BlocBuilder<LibraryCubit, LibraryState>(
          bloc: library,
          builder: (context, state) {
            if (state.owner == null ||
                state.owner != library.repository.userId) {
              return const Center(child: Text('Sign in to use Your Library.'));
            }
            return RefreshIndicator(
                onRefresh: () => library.load(),
                child: ListView(padding: Ui.page(context), children: [
                  MusicHero(
                      eyebrow: 'MADE BY YOU',
                      title: 'Your Library',
                      description:
                          'Every playlist. Every favorite. All your own.',
                      artwork: const MusicArtwork(
                          icon: Icons.favorite, seed: 'liked'),
                      actions: [
                        MusicButton(
                            label: 'Liked Songs',
                            icon: Icons.favorite,
                            onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                    builder: (_) => const ProfilePage())))
                      ]),
                  const SizedBox(height: 28),
                  TextField(
                      controller: search,
                      maxLength: 100,
                      onSubmitted: (value) => library.load(query: value),
                      decoration: InputDecoration(
                          labelText: 'Search your playlists',
                          suffixIcon: IconButton(
                              onPressed: () => library.load(query: search.text),
                              icon: const Icon(Icons.search)))),
                  Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        DropdownButton<LibrarySort>(
                            value: library.sort,
                            onChanged: (value) => library.load(order: value),
                            items: const [
                              DropdownMenuItem(
                                  value: LibrarySort.updated,
                                  child: Text('Recently updated')),
                              DropdownMenuItem(
                                  value: LibrarySort.created,
                                  child: Text('Newest first')),
                              DropdownMenuItem(
                                  value: LibrarySort.name, child: Text('Name'))
                            ]),
                        FilledButton.icon(
                            onPressed: state.busy
                                ? null
                                : () => editPlaylist(context, library),
                            icon: const Icon(Icons.add),
                            label: const Text('Create playlist'))
                      ]),
                  if (state.loading) const LoadingSkeleton(),
                  if (state.error != null)
                    _Retry(message: state.error!, retry: () => library.load()),
                  if (!state.loading &&
                      state.error == null &&
                      state.playlists.isEmpty)
                    MusicEmptyState(
                        title: 'Your collection starts here',
                        message:
                            'Make a playlist for a mood, a moment, or someone special.',
                        action: 'Create playlist',
                        onAction: () => editPlaylist(context, library)),
                  LayoutBuilder(builder: (context, c) {
                    final cols = c.maxWidth < 600
                        ? 2
                        : (c.maxWidth / 210).floor().clamp(2, 6);
                    final width = (c.maxWidth - (cols - 1) * 16) / cols;
                    return GridView(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: cols,
                            mainAxisSpacing: 16,
                            crossAxisSpacing: 16,
                            mainAxisExtent: math.max(
                                width / .68,
                                width +
                                    16 +
                                    MediaQuery.textScalerOf(context)
                                        .scale(44))),
                        children: [
                          for (final playlist in state.playlists)
                            MusicCard(
                                title: playlist.name,
                                subtitle: '${playlist.count} songs',
                                kind: MusicCardKind.playlist,
                                onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                        builder: (_) => PlaylistDetailPage(
                                            id: playlist.id))))
                        ]);
                  }),
                  if (state.hasMore)
                    TextButton(
                        onPressed: state.loading
                            ? null
                            : () => library.load(more: true),
                        child: const Text('Load more')),
                ]));
          }));
}

class _Retry extends StatelessWidget {
  final String message;
  final VoidCallback retry;
  const _Retry({required this.message, required this.retry});
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.all(16),
      child: Column(children: [
        Text(message),
        TextButton(onPressed: retry, child: const Text('Retry'))
      ]));
}

class PlaylistDetailPage extends StatefulWidget {
  final String id;
  const PlaylistDetailPage({super.key, required this.id});
  @override
  State<PlaylistDetailPage> createState() => _PlaylistDetailPageState();
}

class _PlaylistDetailPageState extends State<PlaylistDetailPage> {
  late final library = sl<LibraryCubit>();
  bool preparing = false;
  @override
  void initState() {
    super.initState();
    unawaited(library.open(widget.id));
  }

  Future<void> play(
      {SongIdentity? start, bool shuffle = false, bool append = false}) async {
    if (preparing) return;
    final owner = library.repository.userId;
    setState(() => preparing = true);
    final result = await library.repository.playbackSongs(widget.id);
    if (!mounted) return;
    setState(() => preparing = false);
    if (owner == null || owner != library.repository.userId) return;
    result.fold((e) => _message(context, e), (references) {
      final known = {
        for (final item in library.state.detail?.items ?? <PlaylistItem>[])
          item.song.identity: item.song
      };
      final songs =
          references.map((song) => known[song.identity] ?? song).toList();
      if (songs.isEmpty) {
        _message(context, 'Playlist is empty.');
        return;
      }
      final player = sl<SongPlayerCubit>();
      if (append) {
        for (final song in songs) {
          player.addToQueue(song);
        }
        _message(context, 'Playlist added to queue.');
      } else {
        final index = start == null
            ? 0
            : songs.indexWhere((song) => song.identity == start);
        if (index < 0) {
          _message(context, 'Playlist changed. Refresh.');
          return;
        }
        unawaited(player.playQueue(songs, index: index, shuffle: shuffle));
      }
    });
  }

  Future<void> delete(MusicPlaylist playlist) async {
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
                title: const Text('Delete playlist?'),
                content: const Text(
                    'Only this playlist and its entries will be removed. Original songs and the playback queue are kept.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialog, false),
                      child: const Text('Cancel')),
                  TextButton(
                      onPressed: () => Navigator.pop(dialog, true),
                      child: const Text('Delete'))
                ]));
    if (confirmed != true || !mounted) return;
    final result = await library.delete(playlist.id);
    if (!mounted) return;
    result.fold((e) => _message(context, e), (_) => Navigator.pop(context));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Playlist'), actions: [
        IconButton(
            tooltip: 'Refresh playlist',
            onPressed: () => library.open(widget.id),
            icon: const Icon(Icons.refresh))
      ]),
      body: BlocBuilder<LibraryCubit, LibraryState>(
          bloc: library,
          builder: (context, state) {
            if (state.owner == null ||
                state.owner != library.repository.userId) {
              return const Center(child: Text('Sign in to use playlists.'));
            }
            final detail = state.detail;
            if (detail == null || detail.playlist.id != widget.id) {
              if (state.loadingDetail) {
                return const Center(child: CircularProgressIndicator());
              }
              return _Retry(
                  message: state.detailError ?? 'Playlist unavailable.',
                  retry: () => library.open(widget.id));
            }
            final playlist = detail.playlist;
            final complete =
                !detail.hasMore && detail.items.length == playlist.count;
            final durationKnown = complete &&
                detail.items.isNotEmpty &&
                detail.items
                    .every((e) => e.song.available && e.song.duration > 0);
            final seconds = detail.items
                .fold<num>(0, (sum, e) => sum + e.song.duration)
                .round();
            final canReorder = complete && !state.busy && !state.loadingDetail;
            return Column(children: [
              if (state.loadingDetail || state.busy || preparing)
                const LinearProgressIndicator(),
              Expanded(
                  child: ReorderableListView.builder(
                      buildDefaultDragHandles: false,
                      header: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                MusicHero(
                                    eyebrow: 'PERSONAL PLAYLIST',
                                    title: playlist.name,
                                    description: playlist.description,
                                    artwork: MusicArtwork(
                                        seed: playlist.name,
                                        icon: Icons.queue_music)),
                                const SizedBox(height: 24),
                                Text(
                                    '${playlist.count} songs${durationKnown ? ' • ${seconds ~/ 60}m ${seconds % 60}s' : ''}'),
                                Wrap(spacing: 8, children: [
                                  FilledButton(
                                      onPressed:
                                          preparing || playlist.count == 0
                                              ? null
                                              : () => play(),
                                      child: const Text('Play')),
                                  OutlinedButton(
                                      onPressed:
                                          preparing || playlist.count == 0
                                              ? null
                                              : () => play(shuffle: true),
                                      child: const Text('Shuffle play')),
                                  TextButton(
                                      onPressed:
                                          preparing || playlist.count == 0
                                              ? null
                                              : () => play(append: true),
                                      child: const Text('Add to queue')),
                                  TextButton(
                                      onPressed: state.busy
                                          ? null
                                          : () => editPlaylist(context, library,
                                              playlist: playlist),
                                      child: const Text('Edit')),
                                  TextButton(
                                      onPressed: state.busy
                                          ? null
                                          : () => delete(playlist),
                                      child: const Text('Delete'))
                                ]),
                                if (detail.warning != null)
                                  Text(detail.warning!),
                                if (state.detailError != null)
                                  _Retry(
                                      message: state.detailError!,
                                      retry: () => library.open(widget.id)),
                                if (detail.hasMore)
                                  const Text(
                                      'Load all entries before dragging to reorder.'),
                                if (detail.items.isEmpty)
                                  const Text(
                                      'No songs yet. Use Add to playlist in a song menu.'),
                              ])),
                      footer: detail.hasMore
                          ? TextButton(
                              onPressed: state.loadingDetail
                                  ? null
                                  : () => library.open(widget.id, more: true),
                              child: const Text('Load more songs'))
                          : null,
                      itemCount: detail.items.length,
                      onReorderItem: (oldIndex, newIndex) async {
                        if (!canReorder) return;
                        final ids = detail.items.map((e) => e.id).toList();
                        ids.insert(newIndex, ids.removeAt(oldIndex));
                        final result = await library.reorder(
                            widget.id, ids, playlist.revision);
                        if (context.mounted) {
                          _result(context, result, 'Order saved.');
                        }
                      },
                      itemBuilder: (context, index) {
                        final item = detail.items[index], song = item.song;
                        return Padding(
                            key: ValueKey(item.id),
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: MusicSongRow(
                                song: song,
                                queue: detail.items.map((e) => e.song).toList(),
                                onPlay: () => play(start: song.identity),
                                additionalActions: [
                                  MusicIconButton(
                                      label: 'Remove from playlist',
                                      icon: Icons.close,
                                      onPressed: state.busy
                                          ? null
                                          : () async {
                                              final result = await library
                                                  .remove(widget.id, item.id);
                                              if (context.mounted) {
                                                _result(context, result,
                                                    'Song removed.');
                                              }
                                            }),
                                  if (canReorder)
                                    ReorderableDragStartListener(
                                        index: index,
                                        child: const Padding(
                                            padding: EdgeInsets.all(12),
                                            child: Icon(Icons.drag_handle))),
                                ]));
                      })),
            ]);
          }));
}

void showAddToPlaylist(BuildContext context, SongEntity song) {
  if (!sl.isRegistered<LibraryCubit>()) return;
  showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => FractionallySizedBox(
          heightFactor: .8, child: _PlaylistChooser(song: song)));
}

class _PlaylistChooser extends StatefulWidget {
  final SongEntity song;
  const _PlaylistChooser({required this.song});
  @override
  State<_PlaylistChooser> createState() => _PlaylistChooserState();
}

class _PlaylistChooserState extends State<_PlaylistChooser> {
  late final library = sl<LibraryCubit>();
  Set<String> memberships = {};
  bool loading = true;
  String? error;
  int ticket = 0;
  String? owner;
  StreamSubscription<String?>? auth;
  @override
  void initState() {
    super.initState();
    owner = library.repository.userId;
    auth = library.repository.userChanges.listen((user) {
      if (user != owner && mounted) {
        ++ticket;
        setState(() {
          memberships = {};
          error = 'Session changed. Close and reopen this menu.';
          loading = false;
        });
      }
    });
    unawaited(load());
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
    });
    await library.load(query: '');
    if (!mounted || current != ticket || owner != library.repository.userId) {
      return;
    }
    final result = await library.repository.memberships(widget.song.identity);
    if (!mounted || current != ticket || owner != library.repository.userId) {
      return;
    }
    setState(() {
      loading = false;
      result.fold((e) => error = e, (value) => memberships = {...value});
    });
  }

  @override
  Widget build(BuildContext context) => SafeArea(
      child: BlocBuilder<LibraryCubit, LibraryState>(
          bloc: library,
          builder: (context, state) {
            if (owner == null ||
                owner != library.repository.userId ||
                owner != state.owner) {
              return const Center(
                  child:
                      Text('Session changed. Sign in and reopen this menu.'));
            }
            return Column(children: [
              const ListTile(title: Text('Add to playlist')),
              FilledButton.icon(
                  onPressed: state.busy
                      ? null
                      : () async {
                          final created = await editPlaylist(context, library);
                          if (created != null && mounted) await load();
                        },
                  icon: const Icon(Icons.add),
                  label: const Text('Create playlist')),
              if (loading || state.loading || state.busy)
                const LinearProgressIndicator(),
              if (error != null || state.error != null)
                _Retry(message: error ?? state.error!, retry: load),
              Expanded(
                  child: ListView(children: [
                if (!loading && state.playlists.isEmpty && state.error == null)
                  const ListTile(
                      title: Text('Create a playlist to add this song.')),
                for (final playlist in state.playlists)
                  ListTile(
                      leading: Icon(memberships.contains(playlist.id)
                          ? Icons.check
                          : Icons.playlist_add),
                      title: Text(playlist.name,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(memberships.contains(playlist.id)
                          ? 'Already added'
                          : '${playlist.count} songs'),
                      enabled: !loading &&
                          !state.busy &&
                          error == null &&
                          !memberships.contains(playlist.id),
                      onTap: () async {
                        final result = await library.add(
                            playlist.id, widget.song.identity);
                        if (!mounted || owner != library.repository.userId) {
                          return;
                        }
                        result.fold((e) => _message(context, e), (_) {
                          setState(() => memberships.add(playlist.id));
                          _message(context, 'Added to playlist.');
                        });
                      }),
                if (state.hasMore)
                  TextButton(
                      onPressed:
                          state.loading ? null : () => library.load(more: true),
                      child: const Text('Load more')),
              ])),
            ]);
          }));
}
