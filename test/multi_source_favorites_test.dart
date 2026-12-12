import 'package:spotify/presentation/profile/bloc/favorite_songs_cubit.dart';
import 'package:spotify/presentation/profile/bloc/favorite_songs_state.dart';
import 'package:spotify/domain/usecases/get_favorite_songs_usecase.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:spotify/domain/entities/favorite_page.dart';
import 'package:spotify/domain/repositories/favorites_repository.dart';
import 'package:spotify/data/repositories/favorites_repository_impl.dart';
import 'package:spotify/data/services/jamendo_api_service.dart';
import 'package:spotify/data/services/song_supabase_service.dart';
import 'package:spotify/data/services/admin_supabase_service.dart';
import 'package:spotify/data/models/song_request.dart';
import 'package:spotify/shared/bloc/favorites/favorites_cubit.dart';
import 'package:spotify/shared/widgets/favorite_button.dart';
import 'widget_test.dart' as legacy;

const uid = '00000000-0000-0000-0000-000000000001';
const sid = '10000000-0000-0000-0000-000000000001';
http.Response response(http.Request request, Object? value,
        {int status = 200}) =>
    http.Response(value == null ? '' : jsonEncode(value), status,
        request: request, headers: {'content-type': 'application/json'});
Map<String, dynamic> songRow([String id = sid]) => {
      'id': id,
      'title': 'Local',
      'artist': 'Artist',
      'duration': 12,
      'releaseDate': '2026-01-01',
      'url': 'https://example.com/internal.mp3'
    };
Map<String, dynamic> externalRow(String id) => {
      'id': id,
      'name': 'Remote',
      'artist_name': 'Creator',
      'duration': 90,
      'audio': 'https://example.com/fresh.mp3',
      'album_name': 'Album'
    };

Future<SupabaseClient> signedClient(
    Future<http.Response> Function(http.Request) handler) async {
  final client = SupabaseClient('https://example.supabase.co', 'test',
      authOptions: AuthClientOptions(
          pkceAsyncStorage: legacy.MemoryAuthStorage(),
          autoRefreshToken: false), httpClient: MockClient((request) async {
    if (request.url.path.endsWith('/token')) {
      return response(request, {
        'access_token': legacy.jwt('authenticated'),
        'refresh_token': 'mock',
        'token_type': 'bearer',
        'expires_in': 3600,
        'user': {
          'id': uid,
          'aud': 'authenticated',
          'email': 'test@example.test',
          'created_at': '2026-01-01T00:00:00Z'
        }
      });
    }
    return handler(request);
  }));
  await client.auth
      .signInWithPassword(email: 'test@example.test', password: 'mock-only');
  return client;
}

class MemoryFavorites implements FavoritesRepository {
  String? user = uid;
  final changes = StreamController<String?>.broadcast(sync: true);
  Set<String> saved = {};
  List<SongEntity> pageSongs = [];
  int writes = 0, reads = 0;
  Future<Either<String, bool>> Function(SongIdentity, bool)? save;
  @override
  String? get userId => user;
  @override
  Stream<String?> get userChanges => changes.stream;
  @override
  Future<Either<String, Set<String>>> getKeys() async {
    reads++;
    return Right({...saved});
  }

  @override
  Future<Either<String, bool>> setFavorite(
      SongIdentity id, bool desired) async {
    writes++;
    if (save != null) return save!(id, desired);
    if (desired) {
      saved.add(id.key);
    } else {
      saved.remove(id.key);
    }
    return Right(desired);
  }

  @override
  Future<Either<String, FavoritePage>> getPage(
          {int offset = 0, int limit = 50}) async =>
      Right(FavoritePage(pageSongs.skip(offset).take(limit).toList(),
          hasMore: offset + limit < pageSongs.length));
}

void main() {
  setUp(() => dotenv.testLoad(fileInput: ''));
  test('two sources keep native IDs and disjoint canonical keys', () {
    final internal = SongIdentity.fromLegacy(sid),
        external = SongIdentity.fromLegacy('jamendo:42');
    expect(internal.sourceId, sid);
    expect(external.sourceId, '42');
    expect(internal.key, 'supabase:$sid');
    expect(external.key, 'jamendo:42');
    expect(SongIdentity(SongSource.supabase, '42').key, isNot(external.key));
    expect(internal.isValid, true);
    expect(external.isValid, true);
    expect(SongIdentity.fromLegacy('jamendo:042').isValid, false);
  });

  test(
      'repository persists only IDs; duplicate set is idempotent and remove is owner-scoped',
      () async {
    final requests = <http.Request>[];
    final client = await signedClient((request) async {
      requests.add(request);
      return response(request, null, status: 201);
    });
    final repo = FavoritesRepositoryImpl(client: client);
    final id = SongIdentity(SongSource.jamendo, '42');
    expect((await repo.setFavorite(id, true)).isRight(), true);
    expect((await repo.setFavorite(id, true)).isRight(), true);
    for (final req in requests) {
      expect(jsonDecode(req.body), {
        'user_id': uid,
        'source': 'jamendo',
        'source_id': '42',
        'song_id': null
      });
      expect(req.headers['Prefer'], contains('ignore-duplicates'));
      expect(
          req.url.queryParameters['on_conflict'], 'user_id,source,source_id');
    }
    await repo.setFavorite(id, false);
    expect(requests.last.method, 'DELETE');
    expect(requests.last.url.queryParameters['user_id'], 'eq.$uid');
    expect(requests.last.url.queryParameters['source_id'], 'eq.42');
    await client.dispose();
  });

  test('native favorites retain song FK; server failure is explicit', () async {
    final client = await signedClient((request) async {
      expect(jsonDecode(request.body)['song_id'], sid);
      return response(request, {'code': '42501', 'message': 'denied'},
          status: 403);
    });
    final repo = FavoritesRepositoryImpl(client: client);
    expect(
        (await repo.setFavorite(SongIdentity(SongSource.supabase, sid), true))
            .isLeft(),
        true);
    await client.dispose();
  });

  test('keys load in batches instead of one request per song', () async {
    var calls = 0;
    final client = await signedClient((request) async {
      calls++;
      expect(request.url.queryParameters['user_id'], 'eq.$uid');
      expect(request.url.queryParameters['select'], 'source,source_id');
      return response(
          request,
          List.generate(
              35, (i) => {'source': 'jamendo', 'source_id': '${i + 1}'}));
    });
    final repo = FavoritesRepositoryImpl(client: client);
    final keys = await repo.getKeys();
    keys.fold((e) => fail(e), (value) => expect(value, hasLength(35)));
    expect(calls, 1);
    await client.dispose();
  });

  test(
      'Profile joins local Songs and batches remote metadata; unavailable entry remains removable',
      () async {
    var dbCalls = 0, apiCalls = 0;
    final client = await signedClient((request) async {
      dbCalls++;
      expect(request.url.queryParameters['select'], contains('song:Songs'));
      expect(request.url.queryParameters['user_id'], 'eq.$uid');
      return response(request, [
        {'source': 'supabase', 'source_id': sid, 'song': songRow()},
        {'source': 'jamendo', 'source_id': '42', 'song': null},
        {'source': 'jamendo', 'source_id': '43', 'song': null},
      ]);
    });
    final api = JamendoApiService(
        clientId: 'test',
        client: MockClient((request) async {
          apiCalls++;
          expect(request.url.queryParameters['id'], '42 43');
          return response(request, {
            'headers': {'status': 'success', 'code': 0},
            'results': [externalRow('42')]
          });
        }));
    final result =
        await FavoritesRepositoryImpl(client: client, jamendo: api).getPage();
    result.fold((e) => fail(e), (page) {
      expect(page.songs, hasLength(3));
      expect(page.songs[1].source, SongSource.jamendo);
      expect(page.songs[1].album, 'Album');
      expect(page.songs[2].available, false);
      expect(page.songs[2].supportsFavorites, true);
      expect(page.songs[2].url, isEmpty);
    });
    expect(dbCalls, 1);
    expect(apiCalls, 1);
    api.close();
    await client.dispose();
  });

  test('Jamendo failure does not hide native favorites', () async {
    final client = await signedClient((request) async => response(request, [
          {'source': 'supabase', 'source_id': sid, 'song': songRow()},
          {'source': 'jamendo', 'source_id': '42', 'song': null},
        ]));
    final api = JamendoApiService(
        clientId: 'test',
        client:
            MockClient((request) async => response(request, {}, status: 503)));
    (await FavoritesRepositoryImpl(client: client, jamendo: api).getPage())
        .fold((e) => fail(e), (page) {
      expect(page.songs.first.available, true);
      expect(page.songs.last.available, false);
      expect(page.warning, isNotNull);
    });
    api.close();
    await client.dispose();
  });

  test('migration missing gives explicit blocker without any write', () async {
    final client = await signedClient((request) async => response(
        request, {'code': '42703', 'message': 'missing source'},
        status: 400));
    (await FavoritesRepositoryImpl(client: client).getKeys()).fold(
        (e) => expect(e, contains('003')),
        (_) => fail('expected migration blocker'));
    await client.dispose();
  });

  test(
      'catalog has no per-song Favorites calls and concurrent requests coalesce',
      () async {
    var calls = 0;
    final client = await signedClient((request) async {
      calls++;
      expect(request.url.path, '/rest/v1/Songs');
      return response(
          request,
          List.generate(
              30,
              (i) => songRow(
                  '10000000-0000-0000-0000-${(i + 1).toString().padLeft(12, '0')}')));
    });
    final service = SongSupabaseServiceImpl(client: client);
    final results = await Future.wait(
        [service.getPlayList(), service.getNewsSongs(), service.getPlayList()]);
    expect(results.every((r) => r.isRight()), true);
    expect(calls, 1);
    results[1].fold((e) => fail(e), (songs) => expect(songs, hasLength(3)));
    await client.dispose();
  });

  test(
      'optimistic toggle rolls back on failure and rapid taps do not duplicate writes',
      () async {
    final repo = MemoryFavorites(), pending = Completer<Either<String, bool>>();
    repo.save = (_, desired) => pending.future;
    final store = FavoritesCubit(repo, observeAuth: false);
    await store.refresh();
    final id = SongIdentity(SongSource.jamendo, '42'),
        first = store.toggle(SongIdentity(SongSource.jamendo, '42'));
    expect(store.state.keys.contains(id.key), true);
    expect((await store.toggle(id)).isLeft(), true);
    expect(repo.writes, 1);
    pending.complete(const Left('network failed'));
    await first;
    expect(store.state.keys.contains(id.key), false);
    expect(store.state.pending, isEmpty);
    expect(store.state.error, 'network failed');
    await store.close();
    await repo.changes.close();
  });

  test(
      'favorite status survives refresh; logout/user switch ignores old writes',
      () async {
    final repo = MemoryFavorites();
    final store = FavoritesCubit(repo, observeAuth: false);
    await store.refresh();
    final id = SongIdentity(SongSource.jamendo, '42');
    await store.toggle(id);
    await store.refresh();
    expect(store.state.keys.contains(id.key), true);
    final delayed = Completer<Either<String, bool>>();
    repo.save = (_, desired) => delayed.future;
    final old = store.toggle(id);
    repo.user = '00000000-0000-0000-0000-000000000002';
    repo.saved = {};
    await store.refresh();
    delayed.complete(const Right(false));
    await old;
    expect(store.state.keys, isEmpty);
    repo.user = null;
    await store.refresh();
    expect(store.state.signedIn, false);
    expect((await store.toggle(id)).isLeft(), true);
    await store.close();
    await repo.changes.close();
  });

  testWidgets(
      'Home and Player buttons share optimistic/confirmed favorite state',
      (tester) async {
    final repo = MemoryFavorites(),
        store = FavoritesCubit(MemoryFavorites(), observeAuth: false);
    await store.close();
    final shared = FavoritesCubit(repo, observeAuth: false);
    await shared.refresh();
    final song = SongEntity(
        title: 'Remote',
        artist: 'Creator',
        duration: 1,
        releaseDate: DateTime.utc(2026),
        isFavorite: false,
        songId: 'jamendo:42',
        url: 'https://example.com/audio',
        source: SongSource.jamendo);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Column(children: [
      FavoriteButton(songEntity: song, favorites: shared),
      FavoriteButton(songEntity: song, favorites: shared),
    ]))));
    await tester.tap(find.byIcon(Icons.favorite_border).first);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.favorite), findsNWidgets(2));
    expect(repo.writes, 1);
    await tester.tap(find.byIcon(Icons.favorite).last);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.favorite_border), findsNWidgets(2));
    await tester.pumpWidget(const SizedBox.shrink());
    await shared.close();
    await repo.changes.close();
  });

  test('staged upload cleanup only deletes owned unreferenced objects',
      () async {
    final requests = <http.Request>[];
    final client = await signedClient((request) async {
      requests.add(request);
      if (request.url.path == '/rest/v1/Songs') return response(request, []);
      return response(
          request, request.method == 'DELETE' ? [] : {'Key': 'mock'},
          status: 200);
    });
    final admin = AdminSupabaseServiceImpl(client: client);
    final cover = (await admin.uploadCoverImage(
            Uint8List.fromList([1, 2, 3]), 'cover.png'))
        .getOrElse(() => throw StateError('mock upload failed'));
    expect(
        (await admin.discardPendingUploads(
                [cover, 'https://foreign.example/object']))
            .isRight(),
        true);
    expect(requests.where((r) => r.method == 'DELETE'), hasLength(1));
    expect(requests.last.url.path, contains('/storage/v1/object/song-covers'));
    await client.dispose();
  });

  test(
      'referenced staged file is retained and successful commit clears cleanup ownership',
      () async {
    var deletes = 0;
    final client = await signedClient((request) async {
      if (request.method == 'DELETE') deletes++;
      if (request.url.path == '/rest/v1/Songs' && request.method == 'GET') {
        return response(request, [
          {'id': sid}
        ]);
      }
      return response(
          request, request.method == 'DELETE' ? [] : {'Key': 'mock'},
          status: 200);
    });
    final admin = AdminSupabaseServiceImpl(client: client);
    final url =
        (await admin.uploadSongFile(Uint8List.fromList([1]), 'song.mp3'))
            .getOrElse(() => throw StateError('mock upload failed'));
    await admin.discardPendingUploads([url]);
    expect(deletes, 0);
    final url2 =
        (await admin.uploadSongFile(Uint8List.fromList([2]), 'second.mp3'))
            .getOrElse(() => throw StateError('mock upload failed'));
    await admin.addSong(CreateSongRequest(
        title: 'Local',
        artist: 'Artist',
        duration: 1,
        releaseDate: DateTime.utc(2026),
        url: url2));
    await admin.discardPendingUploads([url2]);
    expect(deletes, 0);
    await client.dispose();
  });
  test('favorite keys paginate beyond one server page', () async {
    var calls = 0;
    final client = await signedClient((request) async {
      calls++;
      final offset = int.parse(request.url.queryParameters['offset']!);
      expect(offset, calls == 1 ? 0 : 500);
      return response(
          request,
          List.generate(calls == 1 ? 500 : 1,
              (i) => {'source': 'jamendo', 'source_id': '${offset + i + 1}'}));
    });
    final result = await FavoritesRepositoryImpl(client: client).getKeys();
    result.fold((e) => fail(e), (keys) => expect(keys, hasLength(501)));
    expect(calls, 2);
    await client.dispose();
  });

  test('Profile pagination keeps order and signals remaining records',
      () async {
    var calls = 0;
    final rows = List.generate(3, (i) {
      final id =
          '10000000-0000-0000-0000-${(i + 1).toString().padLeft(12, '0')}';
      return {'source': 'supabase', 'source_id': id, 'song': songRow(id)};
    });
    final client = await signedClient((request) async {
      calls++;
      final offset = int.parse(request.url.queryParameters['offset']!);
      return response(request, rows.skip(offset).take(3).toList());
    });
    final repo = FavoritesRepositoryImpl(client: client);
    (await repo.getPage(limit: 2)).fold((e) => fail(e), (p) {
      expect(p.songs, hasLength(2));
      expect(p.hasMore, true);
    });
    (await repo.getPage(offset: 2, limit: 2)).fold((e) => fail(e), (p) {
      expect(p.songs, hasLength(1));
      expect(p.hasMore, false);
    });
    expect(calls, 2);
    await client.dispose();
  });

  test('Profile restores a removed row if optimistic save fails', () async {
    final repo = MemoryFavorites();
    final song = SongEntity(
        title: 'Remote',
        artist: 'Creator',
        duration: 1,
        releaseDate: DateTime.utc(2026),
        isFavorite: true,
        songId: 'jamendo:42',
        url: 'https://example.com/stream',
        source: SongSource.jamendo);
    repo.saved = {song.identity.key};
    repo.pageSongs = [song];
    final store = FavoritesCubit(repo, observeAuth: false);
    await store.refresh();
    final profile = FavoriteSongsCubit(
        favorites: store, loadPage: GetFavoriteSongsUseCase(repository: repo));
    await profile.getFavoriteSongs();
    expect((profile.state as FavoriteSongsLoaded).favoriteSongs, hasLength(1));
    final save = Completer<Either<String, bool>>();
    repo.save = (_, desired) => save.future;
    final operation = store.toggle(song.identity);
    await Future<void>.delayed(Duration.zero);
    expect((profile.state as FavoriteSongsLoaded).favoriteSongs, isEmpty);
    save.complete(const Left('database unavailable'));
    await operation;
    await Future<void>.delayed(Duration.zero);
    expect((profile.state as FavoriteSongsLoaded).favoriteSongs, hasLength(1));
    await profile.close();
    await store.close();
    await repo.changes.close();
  });

  test('uncertain database save never claims definitive rejection', () async {
    final client = await signedClient(
        (request) async => throw http.ClientException('connection lost'));
    final admin = AdminSupabaseServiceImpl(client: client);
    final result = await admin.addSong(CreateSongRequest(
        title: 'Test',
        artist: 'Test',
        duration: 1,
        releaseDate: DateTime.utc(2026),
        url: 'https://example.com/existing'));
    result.fold((e) => expect(e, startsWith('Save status unknown.')),
        (_) => fail('expected uncertain save'));
    await client.dispose();
  });
}
