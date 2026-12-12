import 'dart:async';
import 'dart:convert';
import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:spotify/data/services/admin_workspace_service.dart';
import 'admin_workspace_test.dart' show WorkspaceFake;
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:spotify/data/models/song_model.dart';
import 'package:spotify/data/models/song_request.dart';
import 'package:spotify/data/models/jamendo_track_model.dart';
import 'package:spotify/data/repositories/catalog_repository_impl.dart';
import 'package:spotify/data/services/admin_supabase_service.dart';
import 'package:spotify/data/services/jamendo_api_service.dart';
import 'package:spotify/domain/entities/catalog.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:spotify/domain/repositories/catalog_repository.dart';
import 'package:spotify/presentation/catalog/catalog_cubit.dart';
import 'package:spotify/presentation/catalog/catalog_pages.dart';
import 'package:spotify/presentation/catalog/catalog_admin.dart';
import 'package:spotify/presentation/song_player/bloc/song_player_cubit.dart';
import 'package:spotify/presentation/song_player/bloc/song_player_state.dart';
import 'package:spotify/service_locator.dart';
import 'multi_source_favorites_test.dart' as f;
import 'global_player_test.dart' as p;

const artistId = '30000000-0000-0000-0000-000000000001';
const albumId = '40000000-0000-0000-0000-000000000001';
const genreId = '50000000-0000-0000-0000-000000000001';
CatalogEntry artist(
        {String id = artistId, SongSource source = SongSource.supabase}) =>
    CatalogEntry(
        id: id,
        name: 'Nghệ sĩ Việt',
        source: source,
        kind: CatalogKind.artists);
T value<T>(Either<String, T> e) => e.fold((e) => throw StateError(e), (v) => v);

class MemoryCatalog implements CatalogRepository {
  final calls = <CatalogQuery>[];
  Future<Either<String, CatalogPage>> Function(CatalogQuery)? read;
  @override
  Future<Either<String, CatalogPage>> load(CatalogQuery q) async {
    calls.add(q);
    if (read != null) return read!(q);
    if (q.kind == CatalogKind.songs) {
      return Right(CatalogPage(songs: [p.a, p.b]));
    }
    return Right(CatalogPage(entries: [artist()]));
  }

  @override
  Future<Either<String, String>> save(
          CatalogKind kind, Map<String, dynamic> fields,
          {String? id}) async =>
      Right(id ?? artistId);
}

Map<String, dynamic> doc(List<Object> rows, {bool more = false}) => {
      'headers': {'status': 'success', 'code': 0},
      'results': rows,
      'has_more': more
    };

void main() {
  test('entity parsers distinguish source IDs and support absent metadata', () {
    final native = CatalogEntry.fromJson(
        {'id': artistId, 'name': '  Nghệ sĩ  ', 'image_url': 'javascript:x'},
        SongSource.supabase,
        CatalogKind.artists);
    expect(native.name, 'Nghệ sĩ');
    expect(native.imageUrl, isNull);
    expect(native.description, isNull);
    final remote = CatalogEntry.fromJson(
        {'id': '42', 'name': 'Same', 'artist_id': '9', 'releasedate': 'bad'},
        SongSource.jamendo,
        CatalogKind.albums);
    expect(remote.artistId, '9');
    expect(remote.releaseDate, isNull);
    expect(remote.kind, CatalogKind.albums);
    expect(
        CatalogEntry.fromJson({'id': '43', 'name': 'Same'}, SongSource.jamendo,
                CatalogKind.artists)
            .key,
        isNot(remote.key));
    expect(
        () => CatalogEntry.fromJson(
            {'id': '042'}, SongSource.jamendo, CatalogKind.artists),
        throwsFormatException);
  });
  test(
      'native and Jamendo track parsing preserve SongIdentity and relation IDs through favorite copy',
      () {
    final native = SongModel.fromJson({
      ...f.songRow(),
      'artist_id': artistId,
      'album_id': albumId,
      'track_number': 3
    }).toEntity().withFavorite(true);
    expect(native.identity, SongIdentity(SongSource.supabase, f.sid));
    expect(native.artistId, artistId);
    expect(native.albumId, albumId);
    expect(native.trackNumber, 3);
    final remote = JamendoTrackModel.fromJson({
      ...f.externalRow('42'),
      'artist_id': '9',
      'album_id': '8',
      'position': '2'
    }).toEntity().withFavorite(true);
    expect(remote.identity, SongIdentity(SongSource.jamendo, '42'));
    expect(remote.artistId, '9');
    expect(remote.albumId, '8');
    expect(remote.trackNumber, 2);
    final single = JamendoTrackModel.fromJson(
        {...f.externalRow('43'), 'album_id': '', 'position': 0}).toEntity();
    expect(single.albumId, isNull);
    expect(single.trackNumber, isNull);
  });
  test(
      'native search literal punctuation and paging use stable order and optional columns',
      () async {
    Uri? uri;
    final client = await f.signedClient((r) async {
      uri = r.url;
      return f.response(r, List.generate(21, (_) => f.songRow()));
    });
    final api = JamendoApiService();
    final repo = CatalogRepositoryImpl(client: client, jamendo: api);
    final page = value(
        await repo.load(const CatalogQuery(term: 'Việt %_"|', offset: 20)));
    expect(page.songs.length, 20);
    expect(page.hasMore, isTrue);
    expect(uri!.queryParameters['offset'], '20');
    expect(uri!.queryParameters['or'], contains(r'\%\_\"|'));
    expect(uri!.queryParameters['select'], '*');
    expect(uri!.queryParameters['order'], contains('id.asc'));
    await client.dispose();
    api.close();
  });
  test(
      'native genres require actual song relation while Admin can select empty categories',
      () async {
    final queries = <String>[];
    final client = await f.signedClient((r) async {
      queries.add(r.url.queryParameters['select']!);
      return f.response(r, []);
    });
    final api = JamendoApiService();
    final repo = CatalogRepositoryImpl(client: client, jamendo: api);
    await repo.load(const CatalogQuery(kind: CatalogKind.genres));
    await repo
        .load(const CatalogQuery(kind: CatalogKind.genres, mode: 'manage'));
    expect(queries, ['*,song_genres!inner(song_id)', '*']);
    await client.dispose();
    api.close();
  });
  test(
      'native relation filters and album order use IDs instead of matching names',
      () async {
    final uris = <Uri>[];
    final client = await f.signedClient((r) async {
      uris.add(r.url);
      return f.response(r, []);
    });
    final api = JamendoApiService();
    final repo = CatalogRepositoryImpl(client: client, jamendo: api);
    await repo.load(const CatalogQuery(artistId: artistId));
    await repo.load(const CatalogQuery(albumId: albumId));
    await repo.load(const CatalogQuery(genreId: genreId));
    expect(uris[0].queryParameters['artist_id'], 'eq.$artistId');
    expect(uris[1].queryParameters['album_id'], 'eq.$albumId');
    expect(uris[1].queryParameters['order'], startsWith('track_number.asc'));
    expect(uris[2].queryParameters['song_genres.genre_id'], 'eq.$genreId');
    await client.dispose();
    api.close();
  });
  test(
      'extended Jamendo uses Edge operations, keeps metadata IDs and never direct fallback',
      () async {
    final bodies = <Map<String, dynamic>>[];
    final client =
        await f.signedClient((r) async => throw StateError('No native call'));
    final api = JamendoApiService(
        devDirect: true,
        clientId: 'mock-not-used',
        sessionScope: () => 'mock-session',
        invoke: (body) async {
          bodies.add(body);
          return FunctionResponse(
              status: 200,
              data: doc(body['operation'] == 'artist_tracks'
                  ? [
                      {...f.externalRow('42'), 'artist_id': '9'}
                    ]
                  : [
                      {'id': '9', 'name': 'Real artist'}
                    ]));
        });
    final repo = CatalogRepositoryImpl(client: client, jamendo: api);
    final page = value(await repo
        .load(const CatalogQuery(source: SongSource.jamendo, artistId: '9')));
    expect(page.songs.single.artistId, '9');
    await repo.load(const CatalogQuery(
        source: SongSource.jamendo,
        kind: CatalogKind.artists,
        term: 'Việt & B'));
    expect(
        bodies.map((b) => b['operation']), ['artist_tracks', 'search_artists']);
    expect(bodies.last['query'], 'Việt & B');
    expect(jsonEncode(bodies), isNot(contains('client_id')));
    await client.dispose();
    api.close();
  });
  test(
      'repository and service dedup in-flight only; next page and refresh fetch again',
      () async {
    int count = 0;
    final gate = Completer<void>();
    final client = await f.signedClient((r) async {
      count++;
      await gate.future;
      return f.response(r, []);
    });
    final api = JamendoApiService();
    final repo = CatalogRepositoryImpl(client: client, jamendo: api);
    final one = repo.load(const CatalogQuery()),
        two = repo.load(const CatalogQuery());
    gate.complete();
    await Future.wait([one, two]);
    expect(count, 1);
    await repo.load(const CatalogQuery(offset: 20));
    await repo.load(const CatalogQuery());
    expect(count, 3);
    int edge = 0;
    final wait = Completer<FunctionResponse>();
    final remote = JamendoApiService(
        sessionScope: () => 'mock',
        invoke: (b) {
          edge++;
          return wait.future;
        });
    final a = remote.catalog({'operation': 'artists'}),
        b = remote.catalog({'operation': 'artists'});
    wait.complete(FunctionResponse(status: 200, data: doc([])));
    await Future.wait([a, b]);
    expect(edge, 1);
    await remote.catalog({'operation': 'artists'});
    expect(edge, 2);
    await client.dispose();
    api.close();
    remote.close();
  });
  test(
      'pre-007 native songs work, normalized catalog missing yields setup error',
      () async {
    final client = await f.signedClient((r) async => r.url.path
            .endsWith('/Songs')
        ? f.response(r, [f.songRow()])
        : f.response(r, {'code': '42P01', 'message': 'missing'}, status: 404));
    final api = JamendoApiService();
    final repo = CatalogRepositoryImpl(client: client, jamendo: api);
    expect(value(await repo.load(const CatalogQuery())).songs.length, 1);
    expect(
        (await repo.load(const CatalogQuery(kind: CatalogKind.artists)))
            .fold((e) => e, (_) => ''),
        contains('migration 007'));
    await client.dispose();
    api.close();
  });
  test(
      'old Edge deployment gives redeploy message; 429 cooldown has no automatic retry',
      () async {
    int calls = 0;
    final api = JamendoApiService(
        sessionScope: () => 'mock',
        invoke: (b) async {
          calls++;
          return FunctionResponse(status: calls == 1 ? 400 : 429, data: {
            'error': {'retry_after': 30}
          });
        });
    expect(
        (await api.catalog({'operation': 'artists'})).fold((e) => e, (_) => ''),
        contains('redeploy'));
    expect(
        (await api.catalog({'operation': 'artists'})).fold((e) => e, (_) => ''),
        contains('Retry after'));
    await api.catalog({'operation': 'albums'});
    expect(calls, 2);
    api.close();
  });
  test(
      'Unified All retains native success when Jamendo fails, separated by type/source',
      () async {
    final repo = MemoryCatalog();
    repo.read = (q) async => q.source == SongSource.jamendo
        ? const Left('Remote unavailable')
        : Right(q.kind == CatalogKind.songs
            ? CatalogPage(songs: [p.a])
            : CatalogPage(entries: [artist()]));
    final c = UnifiedSearchCubit(repo);
    await c.submit('Việt');
    expect(c.state.groups.length, 6);
    expect(c.state.groups['supabase:songs']!.page.songs.length, 1);
    expect(c.state.groups['jamendo:albums']!.error, 'Remote unavailable');
    await c.submit('Việt', kind: CatalogKind.artists);
    expect(c.state.groups.length, 2);
    expect(repo.calls.last.kind, CatalogKind.artists);
    await c.close();
  });
  test(
      'Search ignores stale response and repeated load-more cannot cancel active page',
      () async {
    final repo = MemoryCatalog();
    final gate = Completer<Either<String, CatalogPage>>();
    repo.read = (q) async {
      if (q.term == 'old') return gate.future;
      return Right(CatalogPage(songs: [p.b], hasMore: q.offset == 0));
    };
    final c = UnifiedSearchCubit(repo);
    final old = c.submit('old', kind: CatalogKind.songs);
    await c.submit('new', kind: CatalogKind.songs);
    gate.complete(Right(CatalogPage(songs: [p.a])));
    await old;
    expect(c.state.groups['supabase:songs']!.page.songs.single.identity,
        p.b.identity);
    final next = Completer<Either<String, CatalogPage>>();
    repo.read = (q) => next.future;
    const group = SearchGroup(SongSource.supabase, CatalogKind.songs);
    final pending = c.more(group);
    await c.more(group);
    next.complete(Right(CatalogPage(songs: [p.c])));
    await pending;
    expect(c.state.groups[group.key]!.loading, isFalse);
    expect(c.state.groups[group.key]!.page.songs.length, 2);
    await c.close();
  });
  test(
      'Catalog pagination errors retain previous page and session changes discard stale state',
      () async {
    final repo = MemoryCatalog();
    final auth = StreamController<String?>.broadcast(sync: true);
    repo.read = (q) async => q.offset > 0
        ? const Left('Next page unavailable')
        : Right(CatalogPage(songs: [p.a], hasMore: true));
    final c = CatalogCubit(repo, const CatalogQuery(),
        userChanges: auth.stream, initialUser: 'one');
    await c.load();
    auth.add('one');
    expect(c.state.page.songs.length, 1);
    await c.load(more: true);
    expect(c.state.error, isNotNull);
    expect(c.state.page.songs.length, 1);
    final pending = Completer<Either<String, CatalogPage>>();
    repo.read = (q) => pending.future;
    final loading = c.load();
    auth.add(null);
    expect(c.state.page.isEmpty, isTrue);
    pending.complete(Right(CatalogPage(songs: [p.b])));
    await loading;
    expect(c.state.page.isEmpty, isTrue);
    await c.close();
    await auth.close();
  });
  test(
      'native normalized song saves all genres through one Admin RPC, old requests stay compatible',
      () async {
    final calls = <String, Map<String, dynamic>>{};
    final client = await f.signedClient((r) async {
      calls[r.url.path] = jsonDecode(r.body) as Map<String, dynamic>;
      return f.response(r, f.sid);
    });
    final service = AdminSupabaseServiceImpl(client: client);
    final request = UpdateSongRequest(
        id: f.sid,
        title: 'Bài Việt',
        artist: 'Nghệ sĩ',
        duration: 20,
        releaseDate: DateTime.utc(2026),
        url: 'https://audio.example/1',
        catalog: SongCatalogSelection(
            artist: artist(),
            genres: [
              CatalogEntry(
                  id: genreId,
                  name: 'Rock',
                  source: SongSource.supabase,
                  kind: CatalogKind.genres)
            ],
            trackNumber: 2));
    expect((await service.updateSong(request)).isRight(), isTrue);
    final body = calls.values.single;
    expect(calls.keys.single, endsWith('/rpc/catalog_save_song'));
    expect(body['p_genres'], [genreId]);
    expect(body['p_id'], f.sid);
    expect(body['p_data']['artist_id'], artistId);
    expect(body['p_data'].containsKey('id'), isFalse);
    expect(
        CreateSongRequest(
                title: 'old',
                artist: 'old',
                duration: 1,
                releaseDate: DateTime.utc(2026),
                url: 'https://example.com')
            .toJson()
            .containsKey('artist_id'),
        isFalse);
    await client.dispose();
  });
  test('invalid query/ID has no native or metadata request', () async {
    int count = 0;
    final client = await f.signedClient((r) async {
      count++;
      return f.response(r, []);
    });
    final api = JamendoApiService();
    final repo = CatalogRepositoryImpl(client: client, jamendo: api);
    expect(
        (await repo.load(const CatalogQuery(artistId: 'not-a-uuid'))).isLeft(),
        isTrue);
    expect((await repo.load(const CatalogQuery(term: 'bad\nquery'))).isLeft(),
        isTrue);
    expect(count, 0);
    await client.dispose();
    api.close();
  });
  testWidgets(
      'small album page shows real metadata, global queue/shuffle and favorite/playlist menu',
      (tester) async {
    final repo = MemoryCatalog();
    repo.read = (q) async => Right(q.kind == CatalogKind.songs
        ? CatalogPage(songs: [p.a, p.b])
        : const CatalogPage(entries: [
            CatalogEntry(
                id: albumId,
                name: 'Album thật',
                source: SongSource.supabase,
                kind: CatalogKind.albums)
          ]));
    late SongPlayerCubit player;
    await tester.runAsync(() async {
      player = SongPlayerCubit(audioPlayer: p.TrackedDecoder());
    });
    sl.registerSingleton<CatalogRepository>(repo);
    sl.registerSingleton<SongPlayerCubit>(player);
    addTearDown(() async {
      await sl.reset();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(const MaterialApp(
        home: CatalogDetailPage(
            entry: CatalogEntry(
                id: albumId,
                name: 'Album thật',
                source: SongSource.supabase,
                kind: CatalogKind.albums))));
    await tester.pumpAndSettle();
    expect(find.text('2 songs • 4m 6s'), findsOneWidget);
    await tester.tap(find.text('Shuffle play'));
    await tester.pumpAndSettle();
    expect(player.queue.length, 2);
    expect((player.state as SongPlayerLoaded).shuffle, isTrue);
    expect(find.byIcon(Icons.favorite_border), findsWidgets);
    expect(find.byType(PopupMenuButton<String>), findsWidgets);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets(
      'Unified Search makes no keystroke requests, missing deployment shows Retry',
      (tester) async {
    final repo = MemoryCatalog();
    repo.read = (q) async =>
        const Left('Catalog requires migration 007 or Edge redeploy.');
    sl.registerSingleton<CatalogRepository>(repo);
    addTearDown(() => sl.reset());
    await tester.pumpWidget(const MaterialApp(home: UnifiedSearchPage()));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Việt & B');
    await tester.pumpAndSettle();
    expect(repo.calls, isEmpty);
    await tester.tap(find.byTooltip('Submit search'));
    await tester.pumpAndSettle();
    expect(repo.calls.length, 6);
    expect(find.text('Retry'), findsWidgets);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets(
      'Admin catalog empty state supports minimal create without Jamendo editing',
      (tester) async {
    final adminFixture = WorkspaceFake();
    sl.registerSingleton<AdminWorkspaceService>(adminFixture,
        dispose: (_) => adminFixture.events.close());
    final repo = MemoryCatalog()
      ..read = (q) async => const Right(CatalogPage());
    sl.registerSingleton<CatalogRepository>(repo);
    addTearDown(() => sl.reset());
    await tester.pumpWidget(const MaterialApp(home: CatalogAdminPage()));
    await tester.pumpAndSettle();
    expect(find.text('Create'), findsWidgets);
    expect(repo.calls.every((q) => q.source == SongSource.supabase), isTrue);
    await tester.tap(find.text('Create').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Bio (optional'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
