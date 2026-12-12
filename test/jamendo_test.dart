import 'dart:async';
import 'dart:convert';
import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:just_audio/just_audio.dart';
import 'package:spotify/data/models/jamendo_track_model.dart';
import 'package:spotify/data/repositories/jamendo_repository_impl.dart';
import 'package:spotify/data/services/jamendo_api_service.dart';
import 'package:spotify/data/services/song_supabase_service.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:spotify/domain/repositories/jamendo_repository.dart';
import 'package:spotify/domain/usecases/get_jamendo_tracks_usecase.dart';
import 'package:spotify/presentation/jamendo/bloc/jamendo_cubit.dart';
import 'package:spotify/presentation/jamendo/bloc/jamendo_state.dart';
import 'package:spotify/presentation/jamendo/widgets/jamendo_discover.dart';
import 'package:spotify/presentation/song_player/bloc/song_player_cubit.dart';
import 'package:spotify/presentation/song_player/bloc/song_player_state.dart';
import 'package:spotify/shared/widgets/favorite_button.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Map<String, dynamic> fixture(
        {String audio = 'https://audio.example/stream.mp3'}) =>
    {
      'id': '42',
      'name': 'Test track',
      'artist_name': 'Test artist',
      'duration': 123,
      'audio': audio,
      'audiodownload': 'https://audio.example/download.mp3',
      'releasedate': '2024-02-01',
      'license_ccurl': 'http://creativecommons.org/licenses/by-nc-sa/3.0/',
    };

String document(List<dynamic> tracks,
        {String status = 'success', int code = 0}) =>
    jsonEncode({
      'headers': {'status': status, 'code': code},
      'results': tracks
    });

JamendoApiService service(http.Client client,
        {Duration timeout = const Duration(seconds: 1)}) =>
    JamendoApiService(client: client, clientId: 'test-only', timeout: timeout);

class FakeRepository implements JamendoRepository {
  final Future<Either<String, List<SongEntity>>> Function(String) callback;
  FakeRepository(this.callback);
  @override
  Future<Either<String, List<SongEntity>>> getTracks({String query = ''}) =>
      callback(query);
}

// Decoder test double, not simulated progress in the application.
class Decoder implements AudioPlayer {
  final positions = StreamController<Duration>.broadcast(sync: true);
  final states = StreamController<PlayerState>.broadcast(sync: true);
  final durations = StreamController<Duration?>.broadcast(sync: true);
  String? loadedUrl;
  bool failLoad = false;
  bool disposed = false;
  ProcessingState processing = ProcessingState.ready;
  @override
  Duration? get duration => const Duration(seconds: 123);
  @override
  ProcessingState get processingState => processing;
  @override
  Stream<Duration> get positionStream => positions.stream;
  @override
  Stream<PlayerState> get playerStateStream => states.stream;
  @override
  Stream<Duration?> get durationStream => durations.stream;
  @override
  Future<Duration?> setUrl(String url,
      {Map<String, String>? headers,
      Duration? initialPosition,
      bool preload = true,
      dynamic tag}) async {
    loadedUrl = url;
    if (failLoad) throw Exception('sensitive-url-must-not-be-surfaced');
    return duration;
  }

  @override
  Future<void> setVolume(double volume) async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> pause() async {
    states.add(PlayerState(false, ProcessingState.ready));
  }

  @override
  Future<void> play() async {
    states.add(PlayerState(true, ProcessingState.ready));
  }

  @override
  Future<void> seek(Duration? position, {int? index}) async {
    positions.add(position ?? Duration.zero);
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    await positions.close();
    await states.close();
    await durations.close();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('parse stream, identity, attribution and optional metadata', () {
    final track = JamendoTrackModel.fromJson(fixture()).toEntity();
    expect(track.songId, 'jamendo:42');
    expect(track.source, SongSource.jamendo);
    expect(track.supportsFavorites, true);
    expect(track.url, 'https://audio.example/stream.mp3');
    expect(track.sourceUrl, 'https://www.jamendo.com/track/42');
    expect(track.licenseUrl, startsWith('https://creativecommons.org/'));
    expect(track.lyricsUrl, isNull);
    expect(track.duration, 123);
  });

  test('missing metadata is safe; download is never used as stream fallback',
      () {
    final track = JamendoTrackModel.fromJson({
      'id': 1,
      'duration': 'NaN',
      'audiodownload': 'https://example.com/download',
    }).toEntity();
    expect(track.title, 'Untitled track');
    expect(track.artist, 'Unknown artist');
    expect(track.duration, 0);
    expect(track.url, isEmpty);
    expect(track.coverUrl, isNull);
    expect(track.licenseUrl, isNull);
  });

  test('rejects malformed IDs and unsafe media URLs', () {
    expect(() => JamendoTrackModel.fromJson({'name': 'No ID'}).toEntity(),
        throwsFormatException);
    for (final audio in [
      'javascript:alert(1)',
      'http://audio.example/track',
      'not a URL'
    ]) {
      expect(JamendoTrackModel.fromJson(fixture(audio: audio)).toEntity().url,
          isEmpty);
    }
  });

  test(
      'repository/usecase requests popular list using mp32 and configured limit',
      () async {
    final api = service(MockClient((request) async {
      expect(request.url.host, 'api.jamendo.com');
      expect(request.url.queryParameters['order'], 'popularity_total');
      expect(request.url.queryParameters['audioformat'], 'mp32');
      expect(request.url.queryParameters['limit'], '20');
      return http.Response(document([fixture()]), 200);
    }));
    final result = await GetJamendoTracksUseCase(JamendoRepositoryImpl(api))();
    result.fold(
        (e) => fail(e), (tracks) => expect(tracks.single.title, 'Test track'));
    api.close();
  });

  test('search encodes artist/title text and uses relevance', () async {
    final api = service(MockClient((request) async {
      expect(request.url.queryParameters['search'], 'A & B Việt');
      expect(request.url.queryParameters['order'], 'relevance');
      return http.Response(document([]), 200);
    }));
    expect((await api.getTracks(query: ' A & B Việt ')).isRight(), true);
    api.close();
  });

  test('timeout yields actionable error without request URL', () async {
    final api = service(MockClient((_) => Completer<http.Response>().future),
        timeout: const Duration(milliseconds: 1));
    final result = await api.getTracks();
    result.fold((error) {
      expect(error, contains('timed out'));
      expect(error, isNot(contains('test-only')));
    }, (_) => fail('timeout expected'));
    api.close();
  });

  test('HTTP 429 is reported without automatic retries', () async {
    var calls = 0;
    final api = service(MockClient((_) async {
      calls++;
      return http.Response('', 429);
    }));
    (await api.getTracks()).fold(
        (error) => expect(error, contains('rate limit')),
        (_) => fail('expected failure'));
    expect(calls, 1);
    api.close();
  });

  test('HTTP failure, network, API error and invalid JSON are safe', () async {
    for (final client in [
      MockClient((_) async => http.Response('test-only', 503)),
      MockClient((_) async => throw http.ClientException('test-only')),
      MockClient((_) async =>
          http.Response(document([], status: 'failed', code: 5), 200)),
      MockClient((_) async => http.Response('not-json test-only', 200)),
      MockClient((_) async => http.Response(
          '{"headers":{"status":"success","code":0},"results":{}}', 200)),
      MockClient((_) async => http.Response(document([null]), 200)),
    ]) {
      final api = service(client);
      (await api.getTracks()).fold(
          (error) => expect(error, isNot(contains('test-only'))),
          (_) => fail('expected error'));
      api.close();
    }
  });

  test('empty list remains empty, missing config performs no request',
      () async {
    var calls = 0;
    final client = MockClient((_) async {
      calls++;
      return http.Response(document([]), 200);
    });
    final emptyApi = service(client);
    (await emptyApi.getTracks())
        .fold((e) => fail(e), (tracks) => expect(tracks, isEmpty));
    final missingApi = JamendoApiService(client: client, clientId: '');
    expect((await missingApi.getTracks()).isLeft(), true);
    expect(calls, 1);
    emptyApi.close();
  });

  test('Supabase model defaults and Jamendo IDs cannot collide', () {
    final song = SongEntity(
        title: 'Local',
        artist: 'Artist',
        duration: 1,
        releaseDate: DateTime.utc(2024),
        isFavorite: false,
        songId: '42',
        url: '');
    expect(song.source, SongSource.supabase);
    expect(song.supportsFavorites, true);
  });

  test('Unauthenticated Jamendo favorites never send Supabase requests',
      () async {
    var calls = 0;
    final client = SupabaseClient('https://example.supabase.co', 'test',
        httpClient: MockClient((_) async {
      calls++;
      return http.Response('[]', 200);
    }));
    final songs = SongSupabaseServiceImpl(client: client);
    expect((await songs.addOrRemoveFavoriteSong('jamendo:42')).isLeft(), true);
    expect(await songs.isFavoriteSong('jamendo:42'), false);
    expect(calls, 0);
    await client.dispose();
  });

  testWidgets('Anonymous favorite button needs no Supabase cubit',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: FavoriteButton(
                songEntity:
                    JamendoTrackModel.fromJson(fixture()).toEntity()))));
    expect(
        tester.widget<IconButton>(find.byType(IconButton)).onPressed, isNull);
    expect(find.byType(Tooltip), findsWidgets);
  });

  test('cubit ignores obsolete queries and retries current query', () async {
    final old = Completer<Either<String, List<SongEntity>>>();
    final calls = <String>[];
    final cubit = JamendoCubit(GetJamendoTracksUseCase(FakeRepository((query) {
      calls.add(query);
      return query == 'old' ? old.future : Future.value(const Right([]));
    })));
    final pending = cubit.load(query: 'old');
    await cubit.load(query: 'new');
    old.complete(const Left('old failure'));
    await pending;
    expect(cubit.state, isA<JamendoLoaded>());
    await cubit.retry();
    expect(calls, ['old', 'new', 'new']);
    await cubit.close();
  });

  testWidgets(
      'Discover displays loading, real-shaped metadata and retry/empty states',
      (tester) async {
    final response = Completer<Either<String, List<SongEntity>>>();
    final usecase =
        GetJamendoTracksUseCase(FakeRepository((query) => response.future));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: JamendoDiscover(getTracks: usecase)))));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    response
        .complete(Right([JamendoTrackModel.fromJson(fixture()).toEntity()]));
    await tester.pumpAndSettle();
    expect(find.text('Test track'), findsOneWidget);
    expect(find.textContaining('Test artist'), findsOneWidget);
    expect(find.text('Original track'), findsOneWidget);
    expect(find.textContaining('License:'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    final emptyUsecase =
        GetJamendoTracksUseCase(FakeRepository((_) async => const Right([])));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: JamendoDiscover(getTracks: emptyUsecase))));
    await tester.pumpAndSettle();
    expect(find.text('No Jamendo tracks found.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('Discover network error offers retry', (tester) async {
    var calls = 0;
    final usecase = GetJamendoTracksUseCase(FakeRepository((_) async {
      calls++;
      return const Left('Network unavailable');
    }));
    await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: JamendoDiscover(getTracks: usecase))));
    await tester.pumpAndSettle();
    expect(find.text('Network unavailable'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(calls, 2);
  });

  test(
      'player uses actual stream URL and decoder position, pause/resume/seek/buffering',
      () async {
    final decoder = Decoder();
    final cubit = SongPlayerCubit(audioPlayer: decoder);
    await cubit.loadSong('https://audio.example/stream.mp3');
    expect(decoder.loadedUrl, 'https://audio.example/stream.mp3');
    expect(cubit.totalDuration.inSeconds, 123);
    await cubit.playSong();
    expect(cubit.isPlaying, true);
    decoder.positions.add(const Duration(seconds: 7));
    expect(cubit.currentPosition.inSeconds, 7);
    await cubit.pauseSong();
    expect(cubit.isPlaying, false);
    await cubit.playSong();
    expect(cubit.isPlaying, true);
    await cubit.seekToPosition(const Duration(seconds: 30));
    expect(cubit.currentPosition.inSeconds, 30);
    decoder.states.add(PlayerState(true, ProcessingState.buffering));
    expect(cubit.isBuffering, true);
    await cubit.loadSong('https://audio.example/second.mp3');
    expect(decoder.loadedUrl, contains('second.mp3'));
    expect(cubit.currentPosition, Duration.zero);
    await cubit.close();
    expect(decoder.disposed, true);
  });

  test('player rejects bad URL and sanitizes decoder load failures', () async {
    final decoder = Decoder();
    final cubit = SongPlayerCubit(audioPlayer: decoder);
    await cubit.loadSong('bad-url');
    expect(cubit.state, isA<SongPlayerFailure>());
    expect(decoder.loadedUrl, isNull);
    decoder.failLoad = true;
    await cubit.loadSong('https://audio.example/broken.mp3');
    expect((cubit.state as SongPlayerFailure).message,
        isNot(contains('sensitive-url')));
    await cubit.close();
  });
}
