import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:spotify/core/theme/app_theme.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:spotify/domain/listening/listening.dart';
import 'package:spotify/domain/listening/listening_tracker.dart';
import 'package:spotify/data/repositories/listening_repository_impl.dart';
import 'package:spotify/data/services/jamendo_api_service.dart';
import 'package:spotify/presentation/listening/listening_pages.dart';
import 'package:spotify/presentation/song_player/bloc/song_player_cubit.dart';
import 'package:spotify/presentation/song_player/bloc/song_player_state.dart';
import 'package:spotify/shared/bloc/favorites/favorites_cubit.dart';
import 'package:spotify/service_locator.dart';
import 'global_player_test.dart' as playback;
import 'multi_source_favorites_test.dart' as old;
import 'jamendo_test.dart' as jamendo;

final track = SongEntity(
    title: 'Bình yên giữa những ngày thành phố rất dài',
    artist: 'Nghệ sĩ Việt Nam',
    duration: 120,
    releaseDate: DateTime.utc(2026),
    isFavorite: false,
    songId: old.sid,
    url: 'https://example.test/audio.mp3',
    artistId: '20000000-0000-0000-0000-000000000001');
SongEntity remote(String id) => SongEntity(
    title: 'Jamendo $id',
    artist: 'Independent artist',
    duration: 120,
    releaseDate: DateTime.utc(2026),
    isFavorite: false,
    songId: 'jamendo:$id',
    url: 'https://example.test/$id.mp3',
    source: SongSource.jamendo,
    artistId: '42');

class MemoryListening extends ListeningRepository {
  String? user = old.uid;
  final changes = StreamController<String?>.broadcast(sync: true);
  final writes = <ListeningCheckpoint>[];
  String? fail;
  int reads = 0, deletes = 0;
  Completer<void>? readGate;
  bool empty = false;
  Future<Either<String, bool>> Function(ListeningCheckpoint)? save;
  @override
  String? get userId => user;
  @override
  Stream<String?> get userChanges => changes.stream;
  @override
  Future<Either<String, bool>> checkpoint(ListeningCheckpoint v) async {
    writes.add(v);
    return save != null
        ? await save!(v)
        : fail == null
            ? const Right(true)
            : Left(fail!);
  }

  List<ListeningEntry> get entries => empty
      ? []
      : List.generate(
          3,
          (i) => ListeningEntry(
              id: 'session-$i',
              song: i == 1 ? remote('41') : track,
              started: DateTime.utc(2026, 12, 11),
              last: DateTime.utc(2026, 12, 11, 8 - i),
              milliseconds: 45000,
              qualified: true));
  @override
  Future<Either<String, ListeningPage>> history(
      {int offset = 0, bool recent = false}) async {
    reads++;
    await readGate?.future;
    return fail != null
        ? Left(fail!)
        : Right(ListeningPage(entries.skip(offset).toList()));
  }

  @override
  Future<Either<String, ListeningStats>> stats(int days) async => fail != null
      ? Left(fail!)
      : Right(ListeningStats(
          milliseconds: empty ? 0 : 135000,
          sessions: empty ? 0 : 3,
          qualified: empty ? 0 : 3,
          unique: empty ? 0 : 2,
          songs: empty
              ? []
              : [
                  {
                    'source': 'supabase',
                    'source_id': track.sourceId,
                    'plays': 2
                  }
                ],
          artists: empty
              ? []
              : [
                  {
                    'source': 'supabase',
                    'source_id': track.artistId,
                    'name': track.artist,
                    'listened_ms': 90000
                  }
                ],
          genres: empty
              ? []
              : [
                  {'name': 'Acoustic', 'listened_ms': 90000}
                ],
          days: empty
              ? []
              : [
                  {'day': '2026-12-10', 'listened_ms': 45000},
                  {'day': '2026-12-11', 'listened_ms': 90000}
                ]));
  @override
  Future<Either<String, List<Map<String, dynamic>>>> charts(String period,
          {bool local = false}) async =>
      fail != null ? Left(fail!) : const Right([]);
  @override
  Future<Either<String, List<SongEntity>>> resolve(
          List<SongIdentity> ids) async =>
      Right(ids
          .map((i) =>
              i.source == SongSource.supabase ? track : remote(i.sourceId))
          .toList());
  @override
  Future<Either<String, bool>> delete({String? id, bool all = false}) async {
    deletes++;
    empty = true;
    return const Right(true);
  }
}

class Clock {
  int ms = 0, serial = 0;
  final repo = MemoryListening();
  late final tracker = ListeningTracker(repo,
      monotonic: () => ms,
      wall: () => DateTime.utc(2026, 12, 11).add(Duration(milliseconds: ms)),
      newId: () =>
          '90000000-0000-0000-0000-${(++serial).toString().padLeft(12, '0')}',
      delay: (_) async {},
      enabled: true);
  int position = 0;
  void sample(
          {bool playing = true,
          int speed = 1,
          int? at,
          int duration = 120000}) =>
      tracker.sample(
          position: Duration(milliseconds: at ?? position),
          duration: Duration(milliseconds: duration),
          playing: playing,
          speed: speed.toDouble());
  void tick(int delta,
      {bool playing = true, int speed = 1, int duration = 120000}) {
    ms += delta;
    position += delta * speed;
    sample(playing: playing, speed: speed, duration: duration);
  }

  Future<void> close() async {
    await tracker.close();
    await repo.changes.close();
  }
}

Future<void> flush() async {
  for (var i = 0; i < 8; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

Future<void> historyShot(
    WidgetTester tester, GlobalKey key, String name) async {
  if (!const bool.fromEnvironment('HISTORY_SCREENSHOTS')) return;
  await tester.runAsync(() async {
    final image =
        await (key.currentContext!.findRenderObject() as RenderRepaintBoundary)
            .toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('docs/screenshots/prompt09-final/fixture-$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  test('no listen from opening, paused position, metadata or disabled tracking',
      () async {
    final c = Clock();
    c.tracker.begin(track);
    for (var i = 0; i < 5; i++) {
      c.tick(1000, playing: false);
    }
    expect(c.tracker.listenedMs, 0);
    expect(c.repo.writes, isEmpty);
    c.tracker.setEnabled(false);
    c.tracker.begin(track);
    c.sample();
    c.tick(3000);
    expect(c.repo.writes, isEmpty);
    await c.close();
  });
  test('30 real seconds qualifies once with coarse cumulative checkpoints',
      () async {
    final c = Clock();
    c.tracker.begin(track);
    c.sample();
    for (var i = 0; i < 31; i++) {
      c.tick(1000);
    }
    await flush();
    expect(c.tracker.listenedMs, 31000);
    expect(c.repo.writes.where((w) => w.qualified).length, 1);
    expect(c.repo.writes.length, lessThan(6));
    expect(c.repo.writes.map((w) => w.id).toSet().length, 1);
    c.tracker.finish();
    await flush();
    expect(c.repo.writes.last.ended, true);
    await c.close();
  });
  test('pause buffering seek and suspended gaps do not add fictitious time',
      () async {
    final c = Clock();
    c.tracker.begin(track);
    c.sample();
    c.tick(1000);
    c.sample(playing: false);
    c.tick(10000, playing: false);
    c.sample();
    c.tick(1000);
    expect(c.tracker.listenedMs, 2000);
    c.tracker.discontinuity();
    c.position = 90000;
    c.sample();
    expect(c.tracker.listenedMs, 2000);
    c.tick(1000);
    c.position = 110000;
    c.ms += 100;
    c.sample();
    expect(c.tracker.listenedMs, 3000);
    c.tick(10000);
    expect(c.tracker.listenedMs, 3000);
    await c.close();
  });
  test('speed 2 counts wall time instead of doubled file progress', () async {
    final c = Clock();
    c.tracker.begin(track);
    c.sample(speed: 2);
    for (var i = 0; i < 5; i++) {
      c.tick(1000, speed: 2);
    }
    expect(c.tracker.listenedMs, 5000);
    await c.close();
  });
  test('short track uses 80 percent real time, including sub-two-second tracks',
      () async {
    final c = Clock();
    c.tracker.begin(track);
    c.sample(duration: 5000);
    for (var i = 0; i < 4; i++) {
      c.tick(1000, duration: 5000);
    }
    await flush();
    expect(c.repo.writes.last.qualified, true);
    c.tracker.begin(track);
    c.sample(duration: 1000);
    c.tick(800, duration: 1000);
    await flush();
    expect(c.repo.writes.last.milliseconds, 800);
    expect(c.repo.writes.last.qualified, true);
    await c.close();
  });
  test('rapid switch and repeated finish never duplicate qualified session IDs',
      () async {
    final c = Clock();
    c.tracker.begin(track);
    c.sample();
    c.tick(1000);
    c.tracker.begin(remote('42'));
    c.position = 0;
    c.sample();
    c.tick(2000);
    c.tracker.finish();
    c.tracker.finish();
    await flush();
    expect(
        c.repo.writes.every((w) => w.song.source == SongSource.jamendo), true);
    expect(c.repo.writes.map((w) => w.id).toSet().length, 1);
    await c.close();
  });
  test('logout invalidates queued retry and never crosses user ownership',
      () async {
    final c = Clock();
    final gate = Completer<Either<String, bool>>();
    c.repo.save = (_) => gate.future;
    c.tracker.begin(track);
    c.sample();
    c.tick(2000);
    c.repo.user = 'other';
    c.repo.changes.add('other');
    gate.complete(const Left('offline'));
    await flush();
    expect(c.repo.writes.length, 1);
    expect(c.tracker.listenedMs, 0);
    c.tracker.begin(track);
    c.sample();
    c.tick(2000);
    await flush();
    expect(c.repo.writes.last.owner, 'other');
    await c.close();
  });
  test(
      'network retries are bounded and recording explicitly pauses after repeated errors',
      () async {
    final c = Clock();
    c.repo.fail = 'offline';
    c.tracker.begin(track);
    c.sample();
    for (var i = 0; i < 50; i++) {
      c.tick(1000);
      await flush();
    }
    expect(c.tracker.listenedMs, 30000);
    expect(c.repo.writes.length, lessThanOrEqualTo(9));
    expect(c.repo.writes.length, greaterThanOrEqualTo(3));
    expect(c.tracker.state.message, contains('paused'));
    await c.close();
  });
  test('missing migration blocks subsequent tick writes until explicit retry',
      () async {
    final c = Clock();
    c.repo.fail = historyUnavailable;
    c.tracker.begin(track);
    c.sample();
    for (var i = 0; i < 60; i++) {
      c.tick(1000);
      await flush();
    }
    expect(c.repo.writes.length, 1);
    c.tracker.setEnabled(true);
    c.tracker.begin(track);
    c.sample();
    c.tick(2000);
    await flush();
    expect(c.repo.writes.length, 2);
    await c.close();
  });
  test('privacy off and delete suppress current pending session', () async {
    final c = Clock();
    c.tracker.begin(track);
    c.sample();
    c.tick(2000);
    await flush();
    final id = c.repo.writes.first.id;
    c.tracker.forget(id: id);
    c.tick(2000);
    c.tracker.finish();
    await flush();
    expect(c.repo.writes.length, 1);
    c.tracker.setEnabled(false);
    c.tracker.begin(track);
    c.sample();
    c.tick(5000);
    expect(c.repo.writes.length, 1);
    await c.close();
  });
  test(
      'single decoder integration: same-song reopen, seek, repeat and duplicate Completed',
      () async {
    final c = Clock();
    final d = playback.TrackedDecoder();
    final p = SongPlayerCubit(audioPlayer: d, tracker: c.tracker);
    await p.selectSong(track, autoPlay: true);
    await flush();
    for (var i = 1; i <= 3; i++) {
      c.ms += 1000;
      d.positions.add(Duration(seconds: i));
    }
    await flush();
    final id = c.repo.writes.first.id;
    await p.selectSong(track);
    await p.seekToPosition(const Duration(seconds: 90));
    expect(c.tracker.listenedMs, 3000);
    p.setRepeat(PlaybackRepeat.one);
    d.complete();
    d.complete();
    await flush();
    for (var i = 1; i <= 3; i++) {
      c.ms += 1000;
      d.positions.add(Duration(seconds: i));
    }
    await flush();
    expect(c.repo.writes.map((w) => w.id).toSet().length, 2);
    expect(c.repo.writes.first.id, id);
    expect(d.loads.length, 1);
    await p.close();
    await c.close();
  });
  test('personalization keeps source identities separate and penalizes repeats',
      () {
    final remoteTrack = remote('42');
    final list = personalize(
        [track, remoteTrack, track], [], {remoteTrack.identity.key});
    expect(list.first, remoteTrack);
    expect(list.length, 2);
    expect(
        historyDay(DateTime.utc(2026, 12, 10, 18),
            now: DateTime.utc(2026, 12, 11)),
        'Today');
  });
  test('repository batches and restores history order', () async {
    int catalogCalls = 0;
    final service = JamendoApiService(
        devDirect: false,
        sessionScope: () => old.uid,
        invoke: (body) async {
          catalogCalls++;
          expect(body['ids'], ['41', '42']);
          return FunctionResponse(status: 200, data: {
            'headers': {'status': 'success', 'code': 0},
            'results': [
              jamendo.fixture()..['id'] = '42',
              jamendo.fixture()..['id'] = '41'
            ]
          });
        });
    final client = await old.signedClient((request) async => old.response(
        request,
        List.generate(
            3,
            (i) => {
                  'id': 'session$i',
                  'source': 'jamendo',
                  'source_id': i == 1 ? '41' : '42',
                  'started_at': '2026-12-11T00:00:00Z',
                  'last_listened_at': '2026-12-11T00:00:01Z',
                  'listened_ms': 30000,
                  'qualified_play': true
                })));
    final repo = ListeningRepositoryImpl(client, service);
    final result = await repo.history();
    final page = result.fold((e) => throw StateError(e), (v) => v);
    expect(
        page.entries.map((e) => e.song.sourceId).toList(), ['42', '41', '42']);
    expect(catalogCalls, 1);
    expect(page.entries.every((e) => e.song.available), true);
    await client.dispose();
    service.close();
  });
  for (final size in [
    const Size(1440, 900),
    const Size(390, 844),
    const Size(320, 640)
  ]) {
    for (final light in [false, true]) {
      testWidgets(
          'History Stats Charts Home ${size.width} ${light ? 'light' : 'dark'} fixtures',
          (tester) async {
        await sl.reset();
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final font = FontLoader('Inter')
          ..addFont(rootBundle.load('assets/fonts/Inter-Variable.ttf'));
        await tester.runAsync(font.load);
        final icons = FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
        await tester.runAsync(icons.load);
        final repo = MemoryListening();
        sl.registerSingleton<ListeningRepository>(repo);
        final privacy = ListeningTracker(repo);
        sl.registerSingleton<ListeningTracker>(privacy);
        final favRepo = old.MemoryFavorites();
        final favorites = FavoritesCubit(favRepo, observeAuth: false);
        sl.registerSingleton<FavoritesCubit>(favorites);
        final p = SongPlayerCubit(audioPlayer: playback.TrackedDecoder());
        sl.registerSingleton<SongPlayerCubit>(p);
        await tester.runAsync(() => p.selectSong(track));
        final pages = <String, Widget>{
          'history': const ListeningHistoryPage(),
          'stats': const ListeningStatsPage(),
          'charts': const ListeningStatsPage(charts: true),
          'home': Scaffold(
              appBar: AppBar(title: const Text('Home sections · fixture')),
              body: ListView(padding: const EdgeInsets.all(16), children: [
                ListeningHome(candidates: [track, remote('42'), remote('43')])
              ]))
        };
        for (final page in pages.entries) {
          final key = GlobalKey();
          await tester.pumpWidget(MaterialApp(
              key: ValueKey(page.key),
              theme: light ? AppTheme.lightTheme : AppTheme.darkTheme,
              builder: (_, child) => RepaintBoundary(key: key, child: child!),
              home: page.value));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: page.key);
          if (const bool.fromEnvironment('HISTORY_SCREENSHOTS')) {
            await tester.runAsync(() async {
              final img = await (key.currentContext!.findRenderObject()
                      as RenderRepaintBoundary)
                  .toImage();
              final bytes =
                  await img.toByteData(format: ui.ImageByteFormat.png);
              final file = File(
                  'docs/screenshots/prompt09-final/fixture-${page.key}-${size.width.toInt()}-${light ? 'light' : 'dark'}.png');
              await file.parent.create(recursive: true);
              await file.writeAsBytes(bytes!.buffer.asUint8List());
              img.dispose();
            });
          }
        }
        repo.fail = historyUnavailable;
        final errorKey = GlobalKey();
        await tester.pumpWidget(MaterialApp(
            builder: (_, child) =>
                RepaintBoundary(key: errorKey, child: child!),
            theme: light ? AppTheme.lightTheme : AppTheme.darkTheme,
            home: const ListeningHistoryPage()));
        await tester.pumpAndSettle();
        expect(find.text(historyUnavailable), findsOneWidget);
        await historyShot(tester, errorKey,
            'error-${size.width.toInt()}-${light ? "light" : "dark"}');
        repo.fail = null;
        repo.empty = true;
        final emptyKey = GlobalKey();
        await tester.pumpWidget(MaterialApp(
            key: const ValueKey("empty"),
            theme: light ? AppTheme.lightTheme : AppTheme.darkTheme,
            builder: (_, child) =>
                RepaintBoundary(key: emptyKey, child: child!),
            home: const ListeningHistoryPage()));
        await tester.pumpAndSettle();
        await historyShot(tester, emptyKey,
            'empty-${size.width.toInt()}-${light ? "light" : "dark"}');
        repo.readGate = Completer<void>();
        final loadingKey = GlobalKey();
        await tester.pumpWidget(MaterialApp(
            key: const ValueKey("loading"),
            theme: light ? AppTheme.lightTheme : AppTheme.darkTheme,
            builder: (_, child) =>
                RepaintBoundary(key: loadingKey, child: child!),
            home: const ListeningHistoryPage()));
        await tester.pump();
        await historyShot(tester, loadingKey,
            'loading-${size.width.toInt()}-${light ? "light" : "dark"}');
        repo.readGate!.complete();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.runAsync(p.close);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          await favorites.close();
          if (sl.isRegistered<ListeningTracker>()) {
            await sl<ListeningTracker>().close();
          }
          await favRepo.changes.close();
          await repo.changes.close();
        });
        await sl.reset();
      });
    }
  }
  testWidgets('delete requires confirmation and never deletes original song',
      (tester) async {
    await sl.reset();
    final repo = MemoryListening();
    sl.registerSingleton<ListeningRepository>(repo);
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.darkTheme, home: const ListeningHistoryPage()));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Clear listening history'));
    await tester.pumpAndSettle();
    expect(repo.deletes, 0);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(repo.deletes, 0);
    await tester.tap(find.byTooltip('Clear listening history'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(repo.deletes, 1);
    expect(find.text('A fresh start'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(repo.changes.close);
    await sl.reset();
  });

  test('missing 009 cached across features; explicit retry rechecks schema',
      () async {
    int calls = 0;
    final client = await old.signedClient((r) async {
      calls++;
      return old.response(r, {'code': 'PGRST202', 'message': 'missing RPC'},
          status: 404);
    });
    final api =
        JamendoApiService(devDirect: false, sessionScope: () => old.uid);
    final repo = ListeningRepositoryImpl(client, api);
    expect((await repo.history()).isLeft(), true);
    expect((await repo.stats(7)).isLeft(), true);
    expect(calls, 1);
    repo.retryAvailability();
    await repo.stats(7);
    expect(calls, 2);
    await client.dispose();
    api.close();
  });
  test(
      'history 429 keeps identity and numbers without direct metadata fallback',
      () async {
    int calls = 0;
    final api = JamendoApiService(
        devDirect: false,
        sessionScope: () => old.uid,
        invoke: (_) async {
          calls++;
          return FunctionResponse(status: 429, data: {'retry_after': 60});
        });
    final client = await old.signedClient((r) async => old.response(r, [
          {
            'id': 'one',
            'source': 'jamendo',
            'source_id': '42',
            'started_at': '2026-12-11T00:00:00Z',
            'last_listened_at': '2026-12-11T00:00:01Z',
            'listened_ms': 35000,
            'qualified_play': true
          }
        ]));
    final repo = ListeningRepositoryImpl(client, api);
    for (var i = 0; i < 2; i++) {
      final result = await repo.history();
      final page = result.fold((e) => throw StateError(e), (p) => p);
      expect(page.entries.single.milliseconds, 35000);
      expect(page.entries.single.song.identity, remote('42').identity);
      expect(page.entries.single.song.available, false);
      expect(page.warning, isNotNull);
    }
    expect(calls, 1);
    await client.dispose();
    api.close();
  });
  test('stop ends session and replay reuses decoder with a new session',
      () async {
    final c = Clock();
    final decoder = playback.TrackedDecoder();
    final p = SongPlayerCubit(audioPlayer: decoder, tracker: c.tracker);
    await p.selectSong(track, autoPlay: true);
    await flush();
    for (var i = 1; i <= 3; i++) {
      c.ms += 1000;
      decoder.positions.add(Duration(seconds: i));
      await flush();
    }
    expect(p.isPlaying, true);
    final oldId = c.repo.writes.first.id;
    await p.stopSong();
    await p.playSong();
    await flush();
    for (var i = 1; i <= 3; i++) {
      c.ms += 1000;
      decoder.positions.add(Duration(seconds: i));
    }
    await flush();
    expect(c.repo.writes.any((w) => w.id != oldId), true);
    await p.close();
    await c.close();
  });
  testWidgets('device opt-in and off never alter playback', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await sl.reset();
    final c = Clock();
    c.tracker.setEnabled(false);
    sl.registerSingleton<ListeningTracker>(c.tracker);
    final d = playback.TrackedDecoder();
    final p = SongPlayerCubit(audioPlayer: d, tracker: c.tracker);
    sl.registerSingleton<SongPlayerCubit>(p);
    await tester.runAsync(() => p.selectSong(track, autoPlay: true));
    await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: HistoryPrivacyControl())));
    await tester.pumpAndSettle();
    expect(c.repo.writes, isEmpty);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    for (var i = 1; i <= 3; i++) {
      c.ms += 1000;
      d.positions.add(Duration(seconds: i));
    }
    await tester.pumpAndSettle();
    expect(c.repo.writes, isNotEmpty);
    expect(p.isPlaying, true);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    final count = c.repo.writes.length;
    c.ms += 1000;
    d.positions.add(const Duration(seconds: 4));
    await tester.pump();
    expect(c.repo.writes.length, count);
    expect(p.isPlaying, true);
    await tester.runAsync(p.close);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(c.close);
    await sl.reset();
  });

  test('history network errors cannot pause or fail the player', () async {
    final c = Clock();
    c.repo.fail = 'offline';
    final d = playback.TrackedDecoder();
    final p = SongPlayerCubit(audioPlayer: d, tracker: c.tracker);
    await p.selectSong(track, autoPlay: true);
    await flush();
    for (var i = 1; i <= 35; i++) {
      c.ms += 1000;
      d.positions.add(Duration(seconds: i));
      await flush();
    }
    expect(p.isPlaying, true);
    expect((p.state as SongPlayerLoaded).error, isNull);
    expect(c.tracker.state.message, contains('paused'));
    await p.close();
    await c.close();
  });
}
