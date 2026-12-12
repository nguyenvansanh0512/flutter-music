import 'package:spotify/presentation/shell/application_frame.dart';
import 'dart:async';
import 'dart:math';
import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:spotify/presentation/song_player/bloc/song_player_cubit.dart';
import 'package:spotify/presentation/song_player/bloc/song_player_state.dart';
import 'package:spotify/presentation/song_player/widgets/playback_ui.dart';
import 'package:spotify/presentation/song_player/pages/song_player.dart';
import 'package:spotify/service_locator.dart';
import 'jamendo_test.dart' as old;

SongEntity song(String id, {SongSource source = SongSource.supabase}) =>
    SongEntity(
        title: 'Track $id',
        artist: 'Artist',
        duration: 123,
        releaseDate: DateTime.utc(2026),
        isFavorite: false,
        songId: source == SongSource.jamendo ? 'jamendo:$id' : id,
        url: 'https://audio.example/$id.mp3',
        source: source);
final a = song('a'), b = song('b'), c = song('42', source: SongSource.jamendo);

class TrackedDecoder extends old.Decoder {
  final buffered = StreamController<Duration>.broadcast(sync: true);
  final events = StreamController<PlaybackEvent>.broadcast(sync: true);
  final loads = <String>[];
  final gates = <String, Completer<Duration?>>{};
  int pauses = 0, plays = 0, disposals = 0, inFlight = 0, maxInFlight = 0;
  @override
  Stream<Duration> get bufferedPositionStream => buffered.stream;
  @override
  Stream<PlaybackEvent> get playbackEventStream => events.stream;
  @override
  Future<Duration?> setUrl(String url,
      {Map<String, String>? headers,
      Duration? initialPosition,
      bool preload = true,
      dynamic tag}) async {
    loads.add(url);
    inFlight++;
    maxInFlight = max(maxInFlight, inFlight);
    try {
      await gates[url]?.future;
      return await super.setUrl(url,
          headers: headers,
          initialPosition: initialPosition,
          preload: preload,
          tag: tag);
    } finally {
      inFlight--;
    }
  }

  @override
  Future<void> pause() async {
    pauses++;
    await super.pause();
  }

  @override
  Future<void> play() async {
    plays++;
    await super.play();
  }

  @override
  Future<void> dispose() async {
    disposals++;
    await buffered.close();
    await events.close();
    await super.dispose();
  }

  void complete() {
    processing = ProcessingState.completed;
    states.add(PlayerState(true, ProcessingState.completed));
  }
}

Future<void> flush() async {
  for (var i = 0; i < 6; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

class LaggingRestartDecoder extends TrackedDecoder {
  @override
  Future<void> play() async {
    if (processing == ProcessingState.completed) {
      plays++;
      states.add(PlayerState(true, ProcessingState.completed));
      scheduleMicrotask(() {
        processing = ProcessingState.ready;
        states.add(PlayerState(true, ProcessingState.ready));
      });
    } else {
      await super.play();
    }
  }
}

SongPlayerLoaded snapshot(SongPlayerCubit p) => p.state as SongPlayerLoaded;
void main() {
  test(
      'decoder lazy, shared across selections, never preloads whole mixed queue',
      () async {
    var factories = 0;
    final d = TrackedDecoder();
    final p = SongPlayerCubit(audioPlayerFactory: () {
      factories++;
      return d;
    });
    expect(factories, 0);
    p.addToQueue(a);
    expect(factories, 0);
    await p.selectSong(a, contextQueue: [a, b, c]);
    expect(factories, 1);
    expect(d.loads, [a.url]);
    d.positions.add(const Duration(seconds: 9));
    await p.selectSong(a);
    expect(p.currentPosition.inSeconds, 9);
    expect(d.loads.length, 1);
    await p.next();
    expect(factories, 1);
    expect(d.loads, [a.url, b.url]);
    await p.close();
    expect(d.disposals, 1);
  });
  test('empty queue and clear upcoming do not create decoder', () async {
    var factories = 0;
    final p = SongPlayerCubit(audioPlayerFactory: () {
      factories++;
      return TrackedDecoder();
    });
    await p.next();
    await p.previous();
    p.clearUpcoming();
    expect(p.queue, isEmpty);
    expect(factories, 0);
    await p.close();
  });
  test(
      'entry IDs distinguish duplicate songs; play next, remove, reorder and clear',
      () async {
    final d = TrackedDecoder();
    final q = SongPlayerCubit(audioPlayer: d);
    await q.selectSong(a, contextQueue: [a, b, c]);
    q.addToQueue(c, next: true);
    q.addToQueue(c);
    expect(q.queue[1].song.identity, c.identity);
    expect(q.queue.map((e) => e.id).toSet().length, 5);
    final current = q.queue.first.id;
    await q.removeEntry(q.queue[1].id);
    expect(q.queue.first.id, current);
    expect(d.loads.length, 1);
    q.reorder(3, 1);
    expect(q.queue[1].song.identity, c.identity);
    expect(q.currentSong!.identity, a.identity);
    q.clearUpcoming();
    expect(q.queue.length, 1);
    expect(d.loads.length, 1);
    await q.close();
  });
  test('removing current selects neighbor; removing last releases decoder',
      () async {
    final d = TrackedDecoder();
    final q = SongPlayerCubit(audioPlayer: d);
    await q.selectSong(a, contextQueue: [a, b]);
    await q.removeEntry(q.queue.first.id);
    expect(q.currentSong!.identity, b.identity);
    await q.removeEntry(q.queue.first.id);
    expect(q.currentSong, isNull);
    expect(q.queue, isEmpty);
    expect(d.disposals, 1);
    await q.close();
  });
  test('previous uses 3 second threshold, next stops at end with repeat off',
      () async {
    final d = TrackedDecoder();
    final p = SongPlayerCubit(audioPlayer: d);
    await p.selectSong(b, contextQueue: [a, b]);
    d.positions.add(const Duration(seconds: 4));
    await p.previous();
    expect(p.currentSong!.identity, b.identity);
    expect(p.currentPosition, Duration.zero);
    d.positions.add(const Duration(seconds: 2));
    await p.previous();
    expect(p.currentSong!.identity, a.identity);
    await p.next();
    await p.playSong();
    await p.next();
    expect(p.isPlaying, false);
    expect(snapshot(p).completed, true);
    await p.close();
  });
  test(
      'duplicate Completed advances once and end does not loop with repeat off',
      () async {
    final d = TrackedDecoder();
    final p = SongPlayerCubit(audioPlayer: d);
    await p.selectSong(a, contextQueue: [a, b, c]);
    await p.playSong();
    d.complete();
    d.complete();
    await flush();
    expect(p.currentSong!.identity, b.identity);
    expect(d.loads.length, 2);
    // Real decoder changes processing state when setUrl loads the next source.
    d.processing = ProcessingState.ready;
    d.states.add(PlayerState(true, ProcessingState.ready));
    await p.selectEntry(p.queue.last.id);
    d.complete();
    d.complete();
    await flush();
    expect(p.currentSong!.identity, c.identity);
    expect(p.isPlaying, false);
    expect(snapshot(p).completed, true);
    await p.close();
  });
  test(
      'repeat one replays decoder without metadata; manual next still advances',
      () async {
    final d = TrackedDecoder();
    final p = SongPlayerCubit(audioPlayer: d);
    await p.selectSong(a, contextQueue: [a, b]);
    p.setRepeat(PlaybackRepeat.one);
    await p.playSong();
    d.complete();
    d.complete();
    await flush();
    expect(p.currentSong!.identity, a.identity);
    expect(d.loads.length, 1);
    expect(p.currentPosition, Duration.zero);
    expect(d.plays, 2);
    await p.next();
    expect(p.currentSong!.identity, b.identity);
    await p.close();
  });
  test('repeat all wraps both a single entry and multiple entries', () async {
    final d = TrackedDecoder();
    final p = SongPlayerCubit(audioPlayer: d);
    await p.selectSong(a);
    p.setRepeat(PlaybackRepeat.all);
    await p.playSong();
    d.complete();
    await flush();
    expect(p.currentSong!.identity, a.identity);
    expect(d.loads.length, 2);
    await p.selectSong(b, contextQueue: [a, b]);
    await p.next();
    expect(p.currentSong!.identity, a.identity);
    await p.close();
  });
  test(
      'shuffle keeps current, visits each future entry once, off restores canonical',
      () async {
    final d = TrackedDecoder();
    final p = SongPlayerCubit(audioPlayer: d, random: Random(3));
    await p.selectSong(a, contextQueue: [a, b, c, song('d'), song('e')]);
    final canonical = p.queue.map((e) => e.id).toList();
    p.setShuffle(true);
    expect(p.currentSong!.identity, a.identity);
    final visited = <String>[p.queue.first.id];
    for (var i = 0; i < 4; i++) {
      await p.next();
      visited.add(p.queue[p.queueIndex].id);
    }
    expect(visited.toSet().length, 5);
    final current = p.currentSong!.identity;
    p.setShuffle(false);
    expect(p.queue.map((e) => e.id), canonical);
    expect(p.currentSong!.identity, current);
    await p.close();
  });
  test('latest metadata wins during rapid source switches', () async {
    final gate = Completer<Either<String, SongEntity>>();
    final d = TrackedDecoder();
    var resolves = 0;
    final p = SongPlayerCubit(
        audioPlayer: d,
        resolve: (s) async {
          resolves++;
          if (s.source == SongSource.jamendo) return await gate.future;
          return Right(s);
        });
    final slow = p.selectSong(c);
    await flush();
    await p.selectSong(b);
    gate.complete(Right(c));
    await slow;
    expect(p.currentSong!.identity, b.identity);
    expect(d.loads, [b.url]);
    expect(resolves, 2);
    await p.close();
  });
  test('decoder mutations serialize and stale setUrl cannot overwrite new song',
      () async {
    final d = TrackedDecoder();
    final gate = Completer<Duration?>();
    d.gates[a.url] = gate;
    final p = SongPlayerCubit(audioPlayer: d);
    final slow = p.selectSong(a);
    await flush();
    final newest = p.selectSong(b);
    gate.complete(const Duration(seconds: 123));
    await slow;
    await newest;
    expect(d.maxInFlight, 1);
    expect(d.loadedUrl, b.url);
    expect(p.currentSong!.identity, b.identity);
    await p.close();
  });
  test(
      'metadata error stops, never skips infinitely; retry refreshes only chosen track',
      () async {
    var calls = 0;
    final d = TrackedDecoder();
    final p = SongPlayerCubit(
        audioPlayer: d,
        resolve: (s) async {
          calls++;
          return const Left('Rate limited. Retry after 60 seconds.');
        });
    await p.selectSong(c, contextQueue: [c, b], autoPlay: true);
    await flush();
    expect(calls, 1);
    expect(d.loads, isEmpty);
    expect(snapshot(p).error, contains('Rate limited'));
    expect(p.currentSong!.identity, c.identity);
    await p.retry();
    expect(calls, 2);
    expect(p.queue.length, 2);
    await p.close();
  });
  test(
      'decoder stream error is sanitized and preserves queue for manual recovery',
      () async {
    final d = TrackedDecoder();
    final p = SongPlayerCubit(audioPlayer: d);
    await p.selectSong(a, contextQueue: [a, b]);
    d.events.addError(Exception('sensitive-url'));
    await flush();
    expect(snapshot(p).error, isNot(contains('sensitive-url')));
    expect(snapshot(p).error, isNotNull);
    expect(p.queue.length, 2);
    expect(d.loads.length, 1);
    await p.close();
  });
  test('Jamendo refreshes per selection; reopening same track does not reset',
      () async {
    var calls = 0;
    final d = TrackedDecoder();
    final p = SongPlayerCubit(
        audioPlayer: d,
        resolve: (s) async {
          if (s.source == SongSource.jamendo) calls++;
          return Right(s);
        });
    await p.selectSong(c, contextQueue: [c, b]);
    await p.selectSong(c);
    expect(calls, 1);
    await p.next();
    await p.previous();
    expect(calls, 2);
    await p.close();
  });
  test(
      'logout and user switch clear session, release old decoder and discard pending metadata',
      () async {
    var owner = 'one';
    final changes = StreamController<String?>.broadcast(sync: true);
    final first = TrackedDecoder(), second = TrackedDecoder();
    var creations = 0;
    final gate = Completer<Either<String, SongEntity>>();
    final p = SongPlayerCubit(
        userId: () => owner.isEmpty ? null : owner,
        userChanges: changes.stream,
        audioPlayerFactory: () => creations++ == 0 ? first : second,
        resolve: (s) => s.source == SongSource.jamendo
            ? gate.future
            : Future.value(Right(s)));
    await p.selectSong(a, autoPlay: true);
    p.setSleep(const Duration(minutes: 5));
    final slow = p.selectSong(c);
    await flush();
    owner = '';
    changes.add(null);
    await flush();
    expect(p.currentSong, isNull);
    expect(p.queue, isEmpty);
    expect(snapshot(p).sleepDeadline, isNull);
    expect(first.disposals, 1);
    gate.complete(Right(c));
    await slow;
    expect(first.loads, [a.url]);
    owner = 'two';
    changes.add(owner);
    await flush();
    await p.selectSong(b);
    expect(creations, 2);
    expect(p.currentSong!.identity, b.identity);
    await p.close();
    await changes.close();
  });
  testWidgets(
      'sleep replaces earlier timer, pauses at deadline and cancel prevents expiry',
      (tester) async {
    final d = TrackedDecoder();
    final p = SongPlayerCubit(audioPlayer: d);
    await tester.runAsync(() async {
      await p.selectSong(a);
      await p.playSong();
    });
    p.setSleep(const Duration(minutes: 5));
    p.setSleep(const Duration(minutes: 10));
    await tester.pump(const Duration(minutes: 5));
    expect(p.isPlaying, true);
    await tester.pump(const Duration(minutes: 5));
    expect(p.isPlaying, false);
    expect(snapshot(p).sleepDeadline, isNull);
    await p.playSong();
    p.setSleep(const Duration(minutes: 5));
    p.cancelSleep();
    await tester.pump(const Duration(minutes: 6));
    expect(p.isPlaying, true);
    await tester.runAsync(p.close);
  });
  test('end of track sleep takes priority over repeat and auto next', () async {
    final d = TrackedDecoder();
    final p = SongPlayerCubit(audioPlayer: d);
    await p.selectSong(a, contextQueue: [a, b]);
    p.setRepeat(PlaybackRepeat.all);
    p.sleepAtTrackEnd();
    await p.playSong();
    d.complete();
    await flush();
    expect(p.currentSong!.identity, a.identity);
    expect(p.isPlaying, false);
    expect(snapshot(p).sleepAtEnd, false);
    expect(d.loads.length, 1);
    await p.close();
  });
  testWidgets(
      'Mini and Full Player share one decoder and retain position after navigation',
      (tester) async {
    frameSurface.value = 'music';
    fullPlayerVisible.value = false;
    addTearDown(() => frameSurface.value = 'auth');
    await sl.reset();
    final d = TrackedDecoder();
    final p = SongPlayerCubit(audioPlayer: d);
    sl.registerSingleton<SongPlayerCubit>(p);
    tester.view.physicalSize = const Size(900, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
        navigatorKey: playbackNavigatorKey,
        navigatorObservers: [playbackRouteObserver],
        builder: (context, child) => PlaybackShell(child: child!),
        home: const Scaffold(body: Text('Home'))));
    expect(find.byKey(const Key('mini-open')), findsNothing);
    await tester.runAsync(() async {
      await p.selectSong(a);
      await p.playSong();
    });
    d.positions.add(const Duration(seconds: 17));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('mini-open')), findsOneWidget);
    await tester.tap(find.byKey(const Key('mini-open')));
    await tester.pumpAndSettle();
    expect(find.byType(SongPlayerPage), findsOneWidget);
    expect(find.text('00:17'), findsOneWidget);
    expect(d.loads.length, 1);
    Navigator.of(tester.element(find.byType(SongPlayerPage))).pop();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('mini-open')), findsOneWidget);
    expect(p.isPlaying, true);
    expect(p.currentPosition.inSeconds, 17);
    expect(d.disposals, 0);
    tester.view.physicalSize = const Size(320, 640);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('mini-open')));
    await tester.pumpAndSettle();
    expect(find.text('00:17'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.runAsync(p.close);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await sl.reset();
  });

  test(
      'shuffle repeat-all starts a new complete cycle without immediate repeat',
      () async {
    final d = TrackedDecoder();
    final p = SongPlayerCubit(audioPlayer: d, random: Random(7));
    await p.selectSong(a, contextQueue: [a, b, c]);
    p.setShuffle(true);
    p.setRepeat(PlaybackRepeat.all);
    await p.next();
    await p.next();
    final last = p.currentSong!.identity;
    await p.next();
    expect(p.currentSong!.identity, isNot(last));
    final ids = {p.currentSong!.identity};
    await p.next();
    ids.add(p.currentSong!.identity);
    await p.next();
    ids.add(p.currentSong!.identity);
    expect(ids.length, 3);
    await p.close();
  });
  test('removing current during metadata load invalidates stale result',
      () async {
    final d = TrackedDecoder();
    final gate = Completer<Either<String, SongEntity>>();
    final p = SongPlayerCubit(
        audioPlayer: d,
        resolve: (s) async {
          if (s.source == SongSource.jamendo) return await gate.future;
          return Right(s);
        });
    final pending = p.selectSong(c, contextQueue: [c, b]);
    await flush();
    await p.removeEntry(p.queue.first.id);
    gate.complete(Right(c));
    await pending;
    expect(p.currentSong!.identity, b.identity);
    expect(d.loads, [b.url]);
    await p.close();
  });
  test(
      'buffered position comes from decoder; play-next survives shuffle toggles',
      () async {
    final d = TrackedDecoder();
    final p = SongPlayerCubit(audioPlayer: d, random: Random(5));
    await p.selectSong(a, contextQueue: [a, b]);
    d.buffered.add(const Duration(seconds: 60));
    expect(snapshot(p).bufferedPosition.inSeconds, 60);
    d.positions.add(const Duration(seconds: 130));
    expect(p.currentPosition, p.totalDuration);
    p.setShuffle(true);
    p.addToQueue(c, next: true);
    p.setShuffle(false);
    expect(p.queue[1].song.identity, c.identity);
    expect(p.currentSong!.identity, a.identity);
    await p.close();
  });
  test('restarting completed track ignores stale Completed until decoder ready',
      () async {
    final d = LaggingRestartDecoder();
    final p = SongPlayerCubit(audioPlayer: d);
    await p.selectSong(b, contextQueue: [a, b]);
    p.setRepeat(PlaybackRepeat.all);
    p.sleepAtTrackEnd();
    await p.playSong();
    d.complete();
    await flush();
    expect(p.isPlaying, false);
    expect(p.currentSong!.identity, b.identity);
    await p.playSong();
    await flush();
    expect(p.currentSong!.identity, b.identity);
    expect(d.loads, [b.url]);
    expect(p.currentPosition, Duration.zero);
    d.complete();
    await flush();
    expect(p.currentSong!.identity, a.identity);
    expect(d.loads.length, 2);
    await p.close();
  });
}
