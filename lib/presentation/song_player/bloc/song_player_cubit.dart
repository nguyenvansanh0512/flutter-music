import 'package:spotify/domain/listening/listening_tracker.dart';
import 'dart:async';
import 'dart:math';
import 'package:dartz/dartz.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:just_audio/just_audio.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'song_player_state.dart';

// One lazy decoder per authenticated session. Routes never own the production decoder.
class SongPlayerCubit extends Cubit<SongPlayerState> {
  AudioPlayer? _audio;
  final AudioPlayer Function() _factory;
  final Future<Either<String, SongEntity>> Function(SongEntity)? resolve;
  final String? Function()? userId;
  final Random random;
  final ListeningTracker? tracker;
  double _speed = 1;
  StreamSubscription<String?>? _auth;
  final _subscriptions = <StreamSubscription<dynamic>>[];
  Future<void> _commands = Future.value();
  int _generation = 0, _serial = 0;
  bool _closing = false,
      _loading = false,
      _playing = false,
      _buffering = false,
      _completed = false,
      _completionArmed = false,
      _playIntent = false,
      _shuffle = false;
  Duration _position = Duration.zero,
      _duration = Duration.zero,
      _buffered = Duration.zero;
  double _volume = 0.5;
  String? _error, _entryId, _owner;
  SongEntity? _song;
  final _normal = <QueueEntry>[];
  final _order = <String>[];
  PlaybackRepeat _repeat = PlaybackRepeat.off;
  Timer? _sleep;
  DateTime? _deadline;
  bool _sleepAtEnd = false;
  SongPlayerCubit(
      {AudioPlayer? audioPlayer,
      AudioPlayer Function()? audioPlayerFactory,
      this.resolve,
      this.tracker,
      this.userId,
      Stream<String?>? userChanges,
      Random? random})
      : _audio = audioPlayer,
        _factory = audioPlayerFactory ?? (() => AudioPlayer()),
        random = random ?? Random(),
        super(SongPlayerLoading()) {
    _owner = userId?.call();
    _auth = userChanges?.distinct().listen((owner) {
      if (owner != _owner) {
        _owner = owner;
        unawaited(resetSession());
      }
    });
  }
  bool _valid(int generation) =>
      !_closing && !isClosed && generation == _generation;
  bool get _authorized =>
      userId == null || userId!() == _owner && _owner != null;
  List<QueueEntry> get queue {
    final entries = {for (final entry in _normal) entry.id: entry};
    return List.unmodifiable(_order.map((id) => entries[id]!));
  }

  int get queueIndex => _order.indexOf(_entryId ?? '');
  SongEntity? get currentSong => _song;
  Duration get currentPosition => _position;
  Duration get totalDuration => _duration;
  bool get isPlaying => _playing;
  bool get isBuffering => _buffering;
  double get currentVolume => _volume;
  bool get fullPlayerAvailable => _song != null;
  void _publish() {
    if (_closing || isClosed) return;
    tracker?.sample(
        position: _position,
        duration: _duration,
        playing: _playing && !_buffering && !_loading && _error == null,
        speed: _speed,
        song: _song);
    emit(SongPlayerLoaded(
        position: _position,
        duration: _duration,
        isPlaying: _playing,
        isBuffering: _buffering,
        bufferedPosition: _buffered,
        isLoading: _loading,
        completed: _completed,
        song: _song,
        queue: queue,
        queueIndex: queueIndex,
        shuffle: _shuffle,
        repeat: _repeat,
        sleepDeadline: _deadline,
        sleepAtEnd: _sleepAtEnd,
        error: _error,
        volume: _volume));
  }

  Future<void> _run(Future<void> Function() command) {
    final next = _commands.then((_) => command());
    _commands = next.catchError((Object _) {});
    return next;
  }

  Future<void> _detach() async {
    final old = List<StreamSubscription<dynamic>>.from(_subscriptions);
    _subscriptions.clear();
    for (final s in old) {
      await s.cancel();
    }
  }

  QueueEntry _entry(SongEntity song) => QueueEntry('entry-${++_serial}', song);
  // Explicit saved-playlist action replaces the queue even when its first song
  // is already playing. Reopening the Full Player keeps selectSong's old rule.
  Future<void> playQueue(List<SongEntity> songs,
      {int index = 0, bool shuffle = false}) async {
    if (!_authorized || songs.isEmpty || index < 0 || index >= songs.length) {
      return;
    }
    _normal.clear();
    _normal.addAll(songs.map(_entry));
    _order.clear();
    _order.addAll(_normal.map((e) => e.id));
    _entryId = _normal[index].id;
    _shuffle = shuffle;
    if (shuffle) {
      // A new shuffled playlist starts at the selected song, then visits all
      // remaining entries once, including entries before it in saved order.
      final rest = _order.where((id) => id != _entryId).toList()
        ..shuffle(random);
      _order
        ..clear()
        ..add(_entryId!)
        ..addAll(rest);
    }
    await selectEntry(_entryId!, autoPlay: true);
  }

  Future<void> selectSong(SongEntity song,
      {List<SongEntity>? contextQueue, bool autoPlay = false}) async {
    if (!_authorized) return;
    if (_song?.identity == song.identity && _error == null) {
      if (autoPlay) await playSong();
      return;
    }
    final songs =
        contextQueue == null || contextQueue.isEmpty ? [song] : contextQueue;
    _normal.clear();
    _normal.addAll(songs.map(_entry));
    if (!_normal.any((e) => e.song.identity == song.identity)) {
      _normal.insert(0, _entry(song));
    }
    _order.clear();
    _order.addAll(_normal.map((e) => e.id));
    _entryId = _normal.firstWhere((e) => e.song.identity == song.identity).id;
    if (_shuffle) _shuffleUpcoming();
    await selectEntry(_entryId!, autoPlay: autoPlay);
  }

  Future<void> selectEntry(String id, {bool autoPlay = true}) async {
    if (!_authorized || !_order.contains(id)) return;
    _entryId = id;
    _song = _normal.firstWhere((e) => e.id == id).song;
    await _load(_song!.url, song: _song, autoPlay: autoPlay);
  }

  Future<void> loadSong(String url) => _load(url);
  Future<void> _load(String url,
      {SongEntity? song, bool autoPlay = false}) async {
    tracker?.begin(song);
    final generation = ++_generation;
    _loading = true;
    _error = null;
    _completed = false;
    _completionArmed = false;
    _playIntent = autoPlay;
    _playing = false;
    _buffering = false;
    _position = Duration.zero;
    _duration = Duration.zero;
    _buffered = Duration.zero;
    if (song == null) {
      emit(SongPlayerLoading());
    } else {
      _publish();
    }
    try {
      await _run(() async {
        if (!_valid(generation)) return;
        await _detach();
        await _audio?.stop();
      });
      if (!_valid(generation) || !_authorized) return;
      if (song != null && resolve != null) {
        final result = await resolve!(song);
        if (!_valid(generation) || !_authorized) return;
        String? failure;
        result.fold((e) => failure = e, (fresh) {
          _song = fresh;
          url = fresh.url;
        });
        if (failure != null) {
          _fail(failure!);
          return;
        }
      }
      final uri = Uri.tryParse(url);
      if (uri == null ||
          !['http', 'https'].contains(uri.scheme) ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty) {
        _fail('Invalid URL provided');
        return;
      }
      await _run(() async {
        if (!_valid(generation) || !_authorized) return;
        final player = _audio ??= _factory();
        await player.setUrl(url).timeout(const Duration(seconds: 20));
        if (!_valid(generation) || !_authorized) {
          await player.stop();
          return;
        }
        await player.setVolume(_volume);
        if (!_valid(generation)) return;
        _duration = player.duration ?? Duration.zero;
        _loading = false;
        _completionArmed = true;
        _attach(player, generation);
        _publish();
        if (_playIntent) unawaited(playSong());
      });
    } catch (_) {
      if (_valid(generation)) {
        _fail('Audio unavailable. Check your connection or try another track.');
      }
    }
  }

  void _attach(AudioPlayer player, int generation) {
    _subscriptions.add(player.positionStream.listen((p) {
      if (_valid(generation) && !_loading) {
        _position = _duration > Duration.zero && p > _duration ? _duration : p;
        checkSleep();
        _publish();
      }
    }, onError: (Object _) {
      if (_valid(generation)) _fail('Audio position unavailable.');
    }));
    _subscriptions.add(player.durationStream.listen((d) {
      if (_valid(generation) && !_loading) {
        _duration = d ?? Duration.zero;
        _publish();
      }
    }));
    _subscriptions.add(player.playerStateStream.listen((s) {
      if (!_valid(generation) || _loading) return;
      _playing = s.playing && s.processingState != ProcessingState.completed;
      _buffering = s.processingState == ProcessingState.loading ||
          s.processingState == ProcessingState.buffering;
      if (s.processingState == ProcessingState.ready) {
        _completionArmed = true;
      }
      if (s.processingState == ProcessingState.completed && _completionArmed) {
        _completionArmed = false;
        tracker?.finish();
        _completed = true;
        _position = _duration;
        _publish();
        scheduleMicrotask(() => _onCompleted(generation));
      } else {
        _publish();
      }
    }));
    // Old decoder test doubles predate these optional streams.
    try {
      _subscriptions.add(player.bufferedPositionStream.listen((p) {
        if (_valid(generation)) {
          _buffered = p;
          _publish();
        }
      }));
    } catch (_) {}
    try {
      _subscriptions.add(player.playbackEventStream.listen((_) {},
          onError: (Object _, StackTrace stack) {
        if (_valid(generation)) {
          _fail('Audio stream failed. Choose another track or retry.');
        }
      }));
    } catch (_) {}
  }

  void _fail(String message) {
    tracker?.finish();
    _loading = false;
    _playing = false;
    _buffering = false;
    _playIntent = false;
    _error = message;
    _completionArmed = false;
    final player = _audio;
    if (player != null) unawaited(player.pause().catchError((Object _) {}));
    if (_closing || isClosed) return;
    if (_song == null) {
      emit(SongPlayerFailure(message: message));
    } else {
      _publish();
    }
  }

  void unavailable(String message) => _fail(message);
  Future<void> _onCompleted(int generation) async {
    if (!_valid(generation)) return;
    if (_sleepAtEnd) {
      cancelSleep();
      await pauseSong();
      return;
    }
    if (!_playIntent) return;
    if (_repeat == PlaybackRepeat.one) {
      await _restart();
      return;
    }
    await next();
  }

  Future<void> _restart() async {
    await playSong();
  }

  Future<void> next() async {
    final index = queueIndex;
    if (index < 0) return;
    if (index + 1 < _order.length) {
      await selectEntry(_order[index + 1], autoPlay: _playIntent);
      return;
    }
    if (_repeat == PlaybackRepeat.all) {
      if (_shuffle && _order.length > 1) {
        final last = _entryId;
        _order.shuffle(random);
        if (_order.first == last) {
          final first = _order.removeAt(0);
          _order.add(first);
        }
      }
      await selectEntry(_order.first, autoPlay: _playIntent);
    } else {
      _completed = true;
      await pauseSong();
    }
  }

  Future<void> previous() async {
    if (_position > const Duration(seconds: 3)) {
      await seekToPosition(Duration.zero);
      return;
    }
    final index = queueIndex;
    if (index > 0) {
      await selectEntry(_order[index - 1], autoPlay: _playIntent);
    } else {
      await seekToPosition(Duration.zero);
    }
  }

  void addToQueue(SongEntity song, {bool next = false}) {
    if (!_authorized) return;
    final entry = _entry(song);
    final index = queueIndex;
    if (next && index >= 0) {
      final canonicalIndex = _normal.indexWhere((e) => e.id == _entryId);
      _normal.insert(canonicalIndex + 1, entry);
      _order.insert(index + 1, entry.id);
    } else {
      _normal.add(entry);
      _order.add(entry.id);
    }
    _publish();
  }

  Future<void> removeEntry(String id) async {
    final index = _order.indexOf(id);
    if (index < 0) return;
    final current = id == _entryId;
    final play = _playIntent;
    _order.remove(id);
    _normal.removeWhere((e) => e.id == id);
    if (current) {
      if (_order.isEmpty) {
        await resetSession();
        return;
      }
      await selectEntry(_order[min(index, _order.length - 1)], autoPlay: play);
    } else {
      _publish();
    }
  }

  void reorder(int oldIndex, int newIndex) {
    if (oldIndex < 0 ||
        oldIndex >= _order.length ||
        newIndex < 0 ||
        newIndex > _order.length) {
      return;
    }
    if (newIndex > oldIndex) newIndex--;
    final entry = _order.removeAt(oldIndex);
    _order.insert(newIndex, entry);
    // A manual reorder becomes the new canonical order, including while shuffled.
    final entries = queue;
    _normal
      ..clear()
      ..addAll(entries);
    _publish();
  }

  void clearUpcoming() {
    final index = queueIndex;
    final removed = _order.skip(index + 1).toSet();
    _order.removeWhere(removed.contains);
    _normal.removeWhere((e) => removed.contains(e.id));
    _publish();
  }

  void _shuffleUpcoming() {
    final index = queueIndex;
    final rest = _order.skip(index + 1).toList()..shuffle(random);
    _order.removeRange(index + 1, _order.length);
    _order.addAll(rest);
  }

  void setShuffle(bool enabled) {
    if (enabled == _shuffle) return;
    _shuffle = enabled;
    if (enabled) {
      _shuffleUpcoming();
    } else {
      _order
        ..clear()
        ..addAll(_normal.map((e) => e.id));
    }
    _publish();
  }

  void setRepeat(PlaybackRepeat mode) {
    _repeat = mode;
    _publish();
  }

  void setSleep(Duration duration) {
    cancelSleep();
    _deadline = DateTime.now().add(duration);
    _sleep = Timer(duration, () {
      _sleep = null;
      _deadline = null;
      unawaited(pauseSong());
      _publish();
    });
    _publish();
  }

  void sleepAtTrackEnd() {
    cancelSleep();
    _sleepAtEnd = true;
    _publish();
  }

  void cancelSleep() {
    _sleep?.cancel();
    _sleep = null;
    _deadline = null;
    _sleepAtEnd = false;
    _publish();
  }

  void checkSleep() {
    if (_deadline != null && !DateTime.now().isBefore(_deadline!)) {
      cancelSleep();
      unawaited(pauseSong());
    }
  }

  void playOrPauseSong() {
    if (_playing || _playIntent && _loading) {
      unawaited(pauseSong());
    } else {
      unawaited(playSong());
    }
  }

  Future<void> playSong() async {
    if (!_authorized || _loading || _error != null || _audio == null) return;
    final generation = _generation;
    _playIntent = true;
    try {
      if (_completed || _audio!.processingState == ProcessingState.completed) {
        tracker?.begin(_song);
        await seekToPosition(Duration.zero);
      }
      if (!_valid(generation)) return;
      unawaited(_audio!.play().catchError((Object _) {
        if (_valid(generation)) {
          _fail('Playback blocked or unavailable. Press Play to retry.');
        }
      }));
    } catch (_) {
      if (_valid(generation)) _fail('Could not play audio. Please try again.');
    }
  }

  Future<void> pauseSong() async {
    _playIntent = false;
    final generation = _generation;
    try {
      await _audio?.pause();
      if (_valid(generation)) {
        _playing = false;
        _publish();
        tracker?.checkpointNow();
      }
    } catch (_) {
      if (_valid(generation)) _fail('Could not pause audio.');
    }
  }

  Future<void> stopSong() async {
    cancelSleep();
    await pauseSong();
    await seekToPosition(Duration.zero);
    tracker?.begin(_song);
  }

  Future<void> seekToPosition(Duration position) async {
    tracker?.discontinuity();
    if (position < Duration.zero || position > _duration) {
      _fail('Invalid seek position');
      return;
    }
    final generation = _generation;
    try {
      if (_completed || _audio?.processingState == ProcessingState.completed) {
        _completionArmed = false;
      }
      await _audio?.seek(position);
      if (_valid(generation)) {
        _position = position;
        if (position < _duration) {
          _completed = false;
          if (_audio?.processingState == ProcessingState.ready) {
            _completionArmed = true;
          }
        }
        _publish();
      }
    } catch (_) {
      if (_valid(generation)) _fail('Could not seek this stream.');
    }
  }

  Future<void> skipForward({Duration duration = const Duration(seconds: 10)}) =>
      seekToPosition(
          _position + duration > _duration ? _duration : _position + duration);
  Future<void> skipBackward(
          {Duration duration = const Duration(seconds: 10)}) =>
      seekToPosition(_position - duration < Duration.zero
          ? Duration.zero
          : _position - duration);
  Future<void> setVolume(double volume) async {
    _volume = volume.clamp(0, 1);
    try {
      await _audio?.setVolume(_volume);
      _publish();
    } catch (_) {
      _fail('Could not change volume.');
    }
  }

  Future<void> setSpeed(double speed) async {
    try {
      tracker?.discontinuity();
      final value = speed.clamp(.5, 2).toDouble();
      await _audio?.setSpeed(value);
      _speed = value;
    } catch (_) {
      _fail('Could not change playback speed.');
    }
  }

  Future<void> retry() async {
    if (_entryId != null) {
      await selectEntry(_entryId!, autoPlay: false);
    } else if (_song != null) {
      await selectSong(_song!);
    }
  }

  Future<void> resetSession() async {
    if (_closing || isClosed) {
      return;
    }
    tracker?.finish();
    ++_generation;
    cancelSleep();
    _normal.clear();
    _order.clear();
    _entryId = null;
    _song = null;
    _playIntent = false;
    _playing = false;
    _loading = false;
    _buffering = false;
    _completed = false;
    _completionArmed = false;
    _position = Duration.zero;
    _duration = Duration.zero;
    _buffered = Duration.zero;
    _error = null;
    _shuffle = false;
    _repeat = PlaybackRepeat.off;
    _speed = 1;
    _publish();
    await _run(() async {
      await _detach();
      final old = _audio;
      _audio = null;
      await old?.dispose();
    });
  }

  @override
  Future<void> close() async {
    tracker?.finish();
    _closing = true;
    ++_generation;
    _sleep?.cancel();
    await _auth?.cancel();
    await _run(() async {
      await _detach();
      await _audio?.dispose();
      _audio = null;
    });
    return super.close();
  }
}
