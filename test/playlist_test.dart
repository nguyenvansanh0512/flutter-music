import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:spotify/data/repositories/playlist_repository_impl.dart';
import 'package:spotify/data/services/jamendo_api_service.dart';
import 'package:spotify/domain/entities/music_playlist.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:spotify/domain/repositories/playlist_repository.dart';
import 'package:spotify/domain/usecases/playlist_actions.dart';
import 'package:spotify/presentation/library/library_cubit.dart';
import 'package:spotify/presentation/library/library_pages.dart';
import 'package:spotify/presentation/song_player/bloc/song_player_cubit.dart';
import 'package:spotify/presentation/song_player/bloc/song_player_state.dart';
import 'package:spotify/presentation/song_player/widgets/playback_ui.dart';
import 'package:spotify/service_locator.dart';
import 'multi_source_favorites_test.dart' as fixture;
import 'global_player_test.dart' as player;

const pid = '20000000-0000-0000-0000-000000000001';
MusicPlaylist playlist(
        {String id = pid,
        String name = 'Nhạc của tôi',
        int count = 2,
        int revision = 3}) =>
    MusicPlaylist(
        id: id,
        name: name,
        count: count,
        revision: revision,
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026));
Map<String, dynamic> row({int count = 2, int revision = 3}) => {
      'id': pid,
      'name': 'Nhạc của tôi',
      'description': 'Riêng tư',
      'revision': revision,
      'created_at': '2026-01-01T00:00:00Z',
      'updated_at': '2026-01-01T00:00:00Z',
      'playlist_songs': [
        {'count': count}
      ]
    };
Map<String, dynamic> item(
        String id, String source, String sourceId, int position) =>
    {
      'id': id,
      'playlist_id': pid,
      'source': source,
      'source_id': sourceId,
      'position': position,
      'song': source == 'supabase' ? fixture.songRow(sourceId) : null
    };
T right<T>(Either<String, T> result) =>
    result.fold((e) => throw StateError(e), (v) => v);

class MemoryPlaylists implements PlaylistRepository {
  String? user = 'one';
  final changes = StreamController<String?>.broadcast(sync: true);
  List<MusicPlaylist> saved = [playlist()];
  List<PlaylistItem> items = [
    PlaylistItem('1', 0, player.a),
    PlaylistItem('2', 1, player.b)
  ];
  int writes = 0, revision = 3;
  String? fail;
  Future<Either<String, PlaylistPage>> Function(String, int)? onList;
  Future<Either<String, PlaylistDetail>> Function(int)? onDetail;
  Future<Either<String, MusicPlaylist>> Function()? onCreate;
  @override
  String? get userId => user;
  @override
  Stream<String?> get userChanges => changes.stream;
  void change(String? value) {
    user = value;
    changes.add(value);
  }

  @override
  Future<Either<String, PlaylistPage>> list(
          {String search = '',
          LibrarySort sort = LibrarySort.updated,
          int offset = 0}) async =>
      onList != null
          ? await onList!(search, offset)
          : fail != null
              ? Left(fail!)
              : Right(PlaylistPage(saved));
  @override
  Future<Either<String, PlaylistDetail>> detail(String id,
          {int offset = 0}) async =>
      onDetail != null
          ? await onDetail!(offset)
          : fail != null
              ? Left(fail!)
              : Right(PlaylistDetail(
                  playlist(count: items.length, revision: revision), items));
  @override
  Future<Either<String, MusicPlaylist>> create(
      String name, String description) async {
    writes++;
    if (onCreate != null) return onCreate!();
    final value = playlist(name: name);
    saved = [...saved, value];
    return Right(value);
  }

  @override
  Future<Either<String, bool>> update(
      String id, String name, String description) async {
    writes++;
    saved = [playlist(name: name)];
    return const Right(true);
  }

  @override
  Future<Either<String, bool>> delete(String id) async {
    writes++;
    saved = [];
    return const Right(true);
  }

  @override
  Future<Either<String, bool>> add(String id, SongIdentity song) async {
    writes++;
    return const Right(true);
  }

  @override
  Future<Either<String, bool>> remove(String id, String entry) async {
    writes++;
    items = items.where((e) => e.id != entry).toList();
    return const Right(true);
  }

  @override
  Future<Either<String, bool>> reorder(
      String id, List<String> entries, int expected) async {
    writes++;
    if (expected != revision) return const Left('Playlist changed. Refresh.');
    items = entries.map((id) => items.firstWhere((e) => e.id == id)).toList();
    revision++;
    return const Right(true);
  }

  @override
  Future<Either<String, Set<String>>> memberships(SongIdentity song) async =>
      const Right({});
  @override
  Future<Either<String, List<SongEntity>>> playbackSongs(String id) async =>
      Right(items.map((e) => e.song).toList());
}

void main() {
  test('validate blank/long values, Unicode and trim before create/update',
      () async {
    final repo = MemoryPlaylists(),
        actions = PlaylistActions(MemoryPlaylists());
    expect(PlaylistActions.validate('   ', ''), isNotNull);
    expect(
        PlaylistActions.validate(List.filled(101, 'a').join(), ''), isNotNull);
    expect(PlaylistActions.validate('Tên', List.filled(1001, 'x').join()),
        isNotNull);
    expect(PlaylistActions.validate('Nhạc Việt 🎵', 'Mô tả'), isNull);
    expect(right(await actions.create(' Nhạc Việt ', ' mô tả ')).name,
        'Nhạc Việt');
    expect((await PlaylistActions(repo).update(pid, ' ', '')).isLeft(), isTrue);
    expect(repo.writes, 0);
    await repo.changes.close();
  });

  test(
      'repository CRUD sends only personal fields; owner is not frontend supplied',
      () async {
    final requests = <Map<String, dynamic>>[];
    final client = await fixture.signedClient((request) async {
      if (request.method == 'POST' || request.method == 'PATCH') {
        requests.add(jsonDecode(request.body) as Map<String, dynamic>);
      }
      return fixture.response(
          request,
          request.method == 'POST'
              ? row()
              : [
                  {'id': pid}
                ]);
    });
    final api = JamendoApiService();
    final repo = PlaylistRepositoryImpl(client: client, jamendo: api);
    expect(right(await repo.create(' Nhạc ', ' Mô tả ')).id, pid);
    expect(right(await repo.update(pid, 'Sửa', '')), isTrue);
    expect(right(await repo.delete(pid)), isTrue);
    expect(requests, [
      {'name': 'Nhạc', 'description': 'Mô tả'},
      {'name': 'Sửa', 'description': ''}
    ]);
    await client.dispose();
    api.close();
  });

  test('list uses owner, literal search, stable sort, counts and pagination',
      () async {
    Uri? listedUri;
    final client = await fixture.signedClient((request) async {
      listedUri = request.url;
      return fixture.response(request, List.generate(31, (_) => row()));
    });
    final api = JamendoApiService();
    final repo = PlaylistRepositoryImpl(client: client, jamendo: api);
    final page = right(await repo.list(
        search: '100%_mix', sort: LibrarySort.name, offset: 30));
    final q = listedUri!.queryParameters;
    expect(q['user_id'], 'eq.${fixture.uid}');
    expect(q['order'], 'name.asc.nullslast,id.desc.nullslast');
    expect(q['name'], r'ilike.%100\%\_mix%');
    expect(q['offset'], '30');
    expect(q['limit'], '31');
    expect(page.playlists.length, 30);
    expect(page.hasMore, isTrue);
    expect(page.playlists.first.count, 2);
    await client.dispose();
    api.close();
  });

  test(
      'detail uses one Edge batch, maps unordered metadata to original positions',
      () async {
    int calls = 0;
    final client =
        await fixture.signedClient((request) async => fixture.response(
            request,
            request.url.path.endsWith('/playlists')
                ? row(count: 3)
                : [
                    item('1', 'jamendo', '42', 0),
                    item('2', 'supabase', fixture.sid, 1),
                    item('3', 'jamendo', '43', 2)
                  ]));
    final api = JamendoApiService(
        devDirect: false,
        sessionScope: () => 'mock-session',
        invoke: (body) async {
          calls++;
          expect(body['operation'], 'batch');
          expect(body['ids'], ['42', '43']);
          expect(body.containsKey('client_id'), isFalse);
          return FunctionResponse(status: 200, data: {
            'headers': {'status': 'success', 'code': 0},
            'results': [fixture.externalRow('43'), fixture.externalRow('42')]
          });
        });
    final repo = PlaylistRepositoryImpl(client: client, jamendo: api);
    final detail = right(await repo.detail(pid));
    expect(calls, 1);
    expect(detail.items.map((e) => e.song.sourceId), ['42', fixture.sid, '43']);
    expect(detail.items.first.song.url, 'https://example.com/fresh.mp3');
    expect(detail.items[1].song.lyricsUrl, isNull);
    await client.dispose();
    api.close();
  });

  test(
      'missing Jamendo/native metadata leaves removable identity; 429 warning survives',
      () async {
    final native = item('2', 'supabase', fixture.sid, 1)..['song'] = null;
    final client = await fixture.signedClient((request) async =>
        fixture.response(
            request,
            request.url.path.endsWith('/playlists')
                ? row()
                : [item('1', 'jamendo', '42', 0), native]));
    int calls = 0;
    final api = JamendoApiService(
        devDirect: false,
        sessionScope: () => 'mock',
        invoke: (body) async {
          calls++;
          return FunctionResponse(status: 429, data: {
            'error': {'retry_after': 30}
          });
        });
    final repo = PlaylistRepositoryImpl(client: client, jamendo: api);
    final detail = right(await repo.detail(pid));
    expect(detail.items.every((e) => !e.song.available && e.song.url.isEmpty),
        isTrue);
    expect(detail.items.map((e) => e.song.sourceId), ['42', fixture.sid]);
    expect(detail.warning, contains('Retry after'));
    await repo.detail(pid);
    expect(calls, 1); // existing service cooldown; no direct fallback
    await client.dispose();
    api.close();
  });

  test('missing migration and RPC produce clear setup message instead of crash',
      () async {
    final client =
        await fixture.signedClient((request) async => fixture.response(
            request,
            {
              'code': request.url.path.contains('/rpc/') ? 'PGRST202' : '42P01',
              'message': 'Missing'
            },
            status: 404));
    final api = JamendoApiService();
    final repo = PlaylistRepositoryImpl(client: client, jamendo: api);
    expect((await repo.list()).fold((e) => e, (_) => ''),
        contains('migration 006'));
    expect(
        (await repo.add(pid, SongIdentity(SongSource.jamendo, '42')))
            .fold((e) => e, (_) => ''),
        contains('migration 006'));
    await client.dispose();
    api.close();
  });

  test(
      'song mutations use guarded RPCs with identity and expected revision, never stream URLs',
      () async {
    final calls = <String, Map<String, dynamic>>{};
    final client = await fixture.signedClient((request) async {
      calls[request.url.path.split('/').last] =
          jsonDecode(request.body) as Map<String, dynamic>;
      return fixture.response(request, null, status: 204);
    });
    final api = JamendoApiService();
    final repo = PlaylistRepositoryImpl(client: client, jamendo: api);
    expect(
        right(await repo.add(
            pid, SongIdentity(SongSource.supabase, fixture.sid))),
        isTrue);
    expect(right(await repo.add(pid, SongIdentity(SongSource.jamendo, '42'))),
        isTrue);
    expect(right(await repo.remove(pid, 'item1')), isTrue);
    expect(right(await repo.reorder(pid, ['item2', 'item1'], 9)), isTrue);
    expect(calls['playlist_add_song'],
        {'p_playlist': pid, 'p_source': 'jamendo', 'p_source_id': '42'});
    expect(calls['playlist_reorder']?['p_revision'], 9);
    expect(jsonEncode(calls), isNot(contains('https:')));
    expect(
        (await repo.add(pid, SongIdentity(SongSource.supabase, 'bad')))
            .isLeft(),
        isTrue);
    await client.dispose();
    api.close();
  });

  test(
      'membership reads identities in one paginated query rather than per playlist',
      () async {
    int reads = 0;
    final client = await fixture.signedClient((request) async {
      reads++;
      expect(request.url.queryParameters['source'], 'eq.jamendo');
      expect(request.url.queryParameters['source_id'], 'eq.42');
      return fixture.response(request, [
        {'id': 'entry', 'playlist_id': pid}
      ]);
    });
    final api = JamendoApiService();
    final repo = PlaylistRepositoryImpl(client: client, jamendo: api);
    expect(
        right(await repo.memberships(SongIdentity(SongSource.jamendo, '42'))),
        {pid});
    expect(reads, 1);
    await client.dispose();
    api.close();
  });

  test(
      'playback reads references only and never preloads Jamendo metadata/audio',
      () async {
    int metadata = 0;
    final client = await fixture.signedClient((request) async =>
        fixture.response(
            request,
            request.url.path.endsWith('/playlists')
                ? row()
                : [
                    item('1', 'jamendo', '42', 0),
                    item('2', 'supabase', fixture.sid, 1)
                  ]));
    final api = JamendoApiService(
        devDirect: false,
        sessionScope: () => 'mock',
        invoke: (body) async {
          metadata++;
          throw StateError('No preload');
        });
    final repo = PlaylistRepositoryImpl(client: client, jamendo: api);
    final songs = right(await repo.playbackSongs(pid));
    expect(songs.map((e) => e.sourceId), ['42', fixture.sid]);
    expect(metadata, 0);
    expect(songs.first.url, isEmpty);
    expect(songs.last.url, isNotEmpty);
    await client.dispose();
    api.close();
  });

  test('repository rejects inconsistent detail snapshot and database conflict',
      () async {
    int summaries = 0;
    final client = await fixture.signedClient((request) async {
      if (request.url.path.contains('/rpc/')) {
        return fixture.response(
            request, {'code': '40001', 'message': 'changed'},
            status: 409);
      }
      if (request.url.path.endsWith('/playlists')) {
        return fixture.response(request, row(revision: ++summaries));
      }
      return fixture.response(request, []);
    });
    final api = JamendoApiService();
    final repo = PlaylistRepositoryImpl(client: client, jamendo: api);
    expect((await repo.detail(pid)).fold((e) => e, (_) => ''),
        contains('Refresh'));
    expect((await repo.reorder(pid, [], 1)).fold((e) => e, (_) => ''),
        contains('Refresh'));
    await client.dispose();
    api.close();
  });

  test('anonymous repository does not issue database or metadata requests',
      () async {
    final client = SupabaseClient('https://example.supabase.co', 'mock-public');
    final api = JamendoApiService();
    final repo = PlaylistRepositoryImpl(client: client, jamendo: api);
    expect((await repo.list()).fold((e) => e, (_) => ''), contains('Sign in'));
    expect((await repo.create('Denied', '')).isLeft(), isTrue);
    expect((await repo.playbackSongs(pid)).isLeft(), isTrue);
    await client.dispose();
    api.close();
  });

  test('library CRUD, removal and reorder refresh state', () async {
    final repo = MemoryPlaylists(), c = LibraryCubit(MemoryPlaylists());
    await c.load();
    expect(c.state.playlists.length, 1);
    await c.create('Thư giãn', '');
    expect(c.state.playlists.length, 2);
    await c.update(pid, 'Mới', '');
    expect(c.state.playlists.single.name, 'Mới');
    await c.open(pid);
    await c.reorder(pid, ['2', '1'], 3);
    expect(c.state.detail!.items.first.id, '2');
    await c.remove(pid, '2');
    expect(c.state.detail!.items.length, 1);
    await c.delete(pid);
    expect(c.state.playlists, isEmpty);
    expect(c.state.detail, isNull);
    await c.close();
    await repo.changes.close();
  });

  test(
      'library drops stale searches and clears lists/detail on User switch/logout',
      () async {
    final repo = MemoryPlaylists();
    final c = LibraryCubit(repo);
    final slow = Completer<Either<String, PlaylistPage>>();
    repo.onList = (query, _) async => query == 'old'
        ? await slow.future
        : Right(PlaylistPage([playlist(name: query)]));
    final first = c.load(query: 'old');
    await c.load(query: 'new');
    slow.complete(Right(PlaylistPage([playlist(name: 'stale')])));
    await first;
    expect(c.state.playlists.single.name, 'new');
    await c.open(pid);
    repo.change('two');
    expect(c.state.playlists, isEmpty);
    expect(c.state.detail, isNull);
    expect(c.search, isEmpty);
    repo.change(null);
    expect(c.state.owner, isNull);
    expect((await c.create('Denied', '')).isLeft(), isTrue);
    expect(repo.writes, 0);
    await c.close();
    await repo.changes.close();
  });

  test(
      'pending save cannot restore previous User state and duplicate taps are blocked',
      () async {
    final repo = MemoryPlaylists();
    final c = LibraryCubit(repo);
    final pending = Completer<Either<String, MusicPlaylist>>();
    repo.onCreate = () => pending.future;
    final first = c.create('First', '');
    expect(c.state.busy, isTrue);
    expect((await c.create('Second', '')).isLeft(), isTrue);
    expect(repo.writes, 1);
    repo.change('two');
    pending.complete(Right(playlist()));
    expect((await first).isLeft(), isTrue);
    expect(c.state.playlists, isEmpty);
    expect(c.state.busy, isFalse);
    await c.close();
    await repo.changes.close();
  });

  test('detail pagination refuses pages from a newer revision', () async {
    final repo = MemoryPlaylists();
    final c = LibraryCubit(repo);
    repo.onDetail = (offset) async => Right(PlaylistDetail(
        playlist(revision: offset == 0 ? 1 : 2),
        [PlaylistItem('$offset', offset, player.a)],
        hasMore: offset == 0));
    await c.open(pid);
    await c.open(pid, more: true);
    expect(c.state.detail, isNull);
    expect(c.state.detailError, contains('Refresh'));
    await c.close();
    await repo.changes.close();
  });

  test('library surfaces database error and retry; empty result clears error',
      () async {
    final repo = MemoryPlaylists()..fail = 'Database unavailable';
    final c = LibraryCubit(repo);
    await c.load();
    expect(c.state.error, 'Database unavailable');
    expect(c.state.loading, isFalse);
    repo.fail = null;
    repo.saved = [];
    await c.load();
    expect(c.state.error, isNull);
    expect(c.state.playlists, isEmpty);
    await c.close();
    await repo.changes.close();
  });

  test('successful save keeps refresh error visible', () async {
    final repo = MemoryPlaylists()..fail = 'Reload unavailable';
    final c = LibraryCubit(repo);
    expect((await c.add(pid, player.c.identity)).isRight(), isTrue);
    expect(c.state.error, 'Reload unavailable');
    expect(c.state.busy, isFalse);
    await c.close();
    await repo.changes.close();
  });

  test(
      'saved playlist replaces queue even for current song; edits do not mutate queue',
      () async {
    final decoder = player.TrackedDecoder();
    final p = SongPlayerCubit(audioPlayer: decoder, random: Random(7));
    await p.selectSong(player.a, contextQueue: [player.a, player.c]);
    await p.playQueue([player.a, player.b]);
    expect(p.queue.map((e) => e.song.identity),
        [player.a.identity, player.b.identity]);
    final ids = p.queue.map((e) => e.id).toSet();
    expect(ids.length, 2);
    expect(p.isPlaying, isTrue);
    final repo = MemoryPlaylists();
    await repo.remove(pid, '1');
    await repo.delete(pid);
    expect(p.queue.length, 2);
    expect(p.currentSong!.identity, player.a.identity);
    await p.playQueue([player.a, player.b, player.c], index: 1, shuffle: true);
    expect(p.queueIndex, 0);
    expect(p.currentSong!.identity, player.b.identity);
    expect(p.queue.map((e) => e.song.identity).toSet().length, 3);
    expect((p.state as SongPlayerLoaded).shuffle, isTrue);
    await p.close();
    await repo.changes.close();
  });

  testWidgets(
      'small Library empty state, editor validation and clear migration error',
      (tester) async {
    final repo = MemoryPlaylists()..saved = [];
    final c = LibraryCubit(repo);
    sl.registerSingleton<LibraryCubit>(c);
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(() async {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      await sl.reset();
      await c.close();
      await repo.changes.close();
    });
    await tester.pumpWidget(const MaterialApp(home: YourLibraryPage()));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, -700));
    await tester.pumpAndSettle();
    expect(find.text('Your collection starts here'), findsOneWidget);
    expect(find.text('Liked Songs'), findsOneWidget);
    await tester.ensureVisible(find.text('Create playlist').first);
    await tester.tap(find.text('Create playlist').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Name must'), findsOneWidget);
    expect(repo.writes, 0);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    repo.fail = 'Playlists are not ready. Apply migration 006.';
    await tester.runAsync(() => c.load());
    await tester.pumpAndSettle();
    expect(find.textContaining('migration 006'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'small detail renders unavailable removable entry, keeps favorites and queue menu',
      (tester) async {
    final repo = MemoryPlaylists();
    repo.items = [
      PlaylistItem(
          'missing',
          0,
          SongEntity(
              title: List.filled(20, 'Tên dài ').join(),
              artist: 'Unavailable',
              duration: 0,
              releaseDate: DateTime.utc(1970),
              isFavorite: false,
              songId: fixture.sid,
              url: '',
              available: false))
    ];
    late LibraryCubit c;
    late SongPlayerCubit p;
    await tester.runAsync(() async {
      c = LibraryCubit(repo);
      p = SongPlayerCubit(audioPlayerFactory: () => player.TrackedDecoder());
    });
    sl.registerSingleton<LibraryCubit>(c);
    sl.registerSingleton<SongPlayerCubit>(p);
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    await tester
        .pumpWidget(const MaterialApp(home: PlaylistDetailPage(id: pid)));
    await tester.pumpAndSettle();
    expect(find.textContaining('Unavailable — removable'), findsOneWidget);
    expect(find.byTooltip('Remove from playlist'), findsOneWidget);
    expect(find.byIcon(Icons.favorite_border), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    addTearDown(() async {
      await c.close();
      await p.close();
      await sl.reset();
      await repo.changes.close();
    });

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets(
      'Add to playlist preserves queue actions and marks membership after save',
      (tester) async {
    final repo = MemoryPlaylists();
    late LibraryCubit c;
    late SongPlayerCubit p;
    await tester.runAsync(() async {
      c = LibraryCubit(repo);
      p = SongPlayerCubit(audioPlayerFactory: () => player.TrackedDecoder());
    });
    sl.registerSingleton<LibraryCubit>(c);
    sl.registerSingleton<SongPlayerCubit>(p);
    await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: SongQueueMenu(song: player.c))));
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    expect(find.text('Play next'), findsOneWidget);
    expect(find.text('Add to queue'), findsOneWidget);
    await tester.tap(find.text('Add to playlist'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nhạc của tôi'));
    await tester.pumpAndSettle();
    expect(repo.writes, 1);
    expect(find.text('Already added'), findsOneWidget);
    await tester.tap(find.text('Nhạc của tôi'));
    await tester.pumpAndSettle();
    expect(repo.writes, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    addTearDown(() async {
      await c.close();
      await p.close();
      await sl.reset();
      await repo.changes.close();
    });
  });
}
