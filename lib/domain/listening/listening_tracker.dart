import 'dart:async';
import 'dart:math';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'listening.dart';

class TrackingStatus {
  final bool enabled;
  final String? message;
  const TrackingStatus(this.enabled, [this.message]);
}

class ListeningTracker extends Cubit<TrackingStatus> {
  final ListeningRepository repository;
  final int Function() monotonic;
  final DateTime Function() wall;
  final String Function() newId;
  final Future<void> Function(Duration) delay;
  final _pending = <String, ListeningCheckpoint>{};
  StreamSubscription<String?>? _auth;
  String? _owner, _id;
  SongEntity? _song;
  DateTime? _started;
  int _heard = 0, _lastSent = 0, _position = 0, _at = 0, _duration = 0;
  bool _eligible = false,
      _sending = false,
      _suppressed = false,
      _blocked = false,
      _wasQualified = false;
  int _epoch = 0;
  int _failures = 0;
  ListeningTracker(this.repository,
      {int Function()? monotonic,
      DateTime Function()? wall,
      String Function()? newId,
      Future<void> Function(Duration)? delay,
      bool enabled = false})
      : monotonic = monotonic ?? _clock(),
        wall = wall ?? DateTime.now,
        newId = newId ?? _uuid,
        delay = delay ?? Future<void>.delayed,
        super(TrackingStatus(enabled)) {
    _owner = repository.userId;
    _auth = repository.userChanges.listen((user) {
      if (user != _owner) {
        _owner = user;
        discard();
      }
    });
  }
  static int Function() _clock() {
    final watch = Stopwatch()..start();
    return () => watch.elapsedMilliseconds;
  }

  static String _uuid() {
    final r = Random.secure();
    final b = List<int>.generate(16, (_) => r.nextInt(256));
    b[6] = (b[6] & 15) | 64;
    b[8] = (b[8] & 63) | 128;
    final s = b.map((v) => v.toRadixString(16).padLeft(2, '0')).join();
    return '${s.substring(0, 8)}-${s.substring(8, 12)}-${s.substring(12, 16)}-${s.substring(16, 20)}-${s.substring(20)}';
  }

  int get listenedMs => _heard;
  void setEnabled(bool value) {
    discard();
    _blocked = false;
    _failures = 0;
    emit(TrackingStatus(value));
  }

  void begin(SongEntity? song) {
    finish();
    _song = song;
    _id = null;
    _started = null;
    _heard = 0;
    _lastSent = 0;
    _wasQualified = false;
    _eligible = false;
    _suppressed = false;
    _duration = 0;
  }

  void discontinuity() {
    _eligible = false;
  }

  void sample(
      {required Duration position,
      required Duration duration,
      required bool playing,
      double speed = 1,
      SongEntity? song}) {
    if (_owner != repository.userId) {
      _owner = repository.userId;
      discard();
      return;
    }
    if (!state.enabled ||
        _blocked ||
        _suppressed ||
        _owner == null ||
        _song == null ||
        !_song!.identity.isValid) {
      return;
    }
    if (song?.identity == _song?.identity) _song = song;
    final now = monotonic(), p = position.inMilliseconds;
    final good =
        playing && duration.inMilliseconds > 0 && speed >= .5 && speed <= 2;
    if (good && _started == null) {
      _started = wall().toUtc();
      _id = newId();
    }
    if (good && _eligible) {
      final elapsed = now - _at, advance = p - _position;
      if (elapsed > 0 &&
          elapsed <= 5000 &&
          advance > 0 &&
          advance <= elapsed * speed + 350) {
        _heard += min(elapsed, (advance / speed).floor());
        _heard = min(_heard, 14400000);
      }
    }
    _position = p;
    _at = now;
    _eligible = good;
    _duration = duration.inMilliseconds;
    if (_heard >= min(2000, max(1, (_duration * .8).ceil()))) {
      final qualified = _duration >= 30000
          ? _heard >= 30000
          : _heard >= (_duration * .8).ceil();
      if (_lastSent == 0 ||
          _heard - _lastSent >= 15000 ||
          qualified && !_wasQualified) {
        _enqueue(false);
        _wasQualified = qualified;
      }
    }
  }

  void checkpointNow() {
    if (_owner == repository.userId) _enqueue(false);
  }

  void finish() {
    if (_owner == repository.userId) _enqueue(true);
    _eligible = false;
    _song = null;
    _id = null;
  }

  void discard() {
    ++_epoch;
    _pending.clear();
    _song = null;
    _id = null;
    _started = null;
    _heard = 0;
    _lastSent = 0;
    _eligible = false;
  }

  void forget({String? id, bool all = false}) {
    if (all) {
      _pending.clear();
    } else {
      _pending.remove(id);
    }
    if (all || _id == id) {
      _suppressed = true;
      _eligible = false;
    }
  }

  void _enqueue(bool ended) {
    if (!state.enabled ||
        _blocked ||
        _suppressed ||
        _id == null ||
        _song == null ||
        _started == null ||
        _heard < min(2000, max(1, (_duration * .8).ceil())) ||
        _duration <= 0 ||
        _owner == null) {
      return;
    }
    if (_pending.length >= 20 && !_pending.containsKey(_id)) {
      _pending.remove(_pending.keys.first);
    }
    _pending[_id!] = ListeningCheckpoint(
        _id!, _owner!, _song!, _started!, _heard, _duration,
        ended: ended);
    _lastSent = _heard;
    unawaited(_drain());
  }

  Future<void> _drain() async {
    if (_sending) return;
    _sending = true;
    try {
      while (_pending.isNotEmpty && !isClosed) {
        final value = _pending.values.first;
        _pending.remove(value.id);
        final epoch = _epoch;
        for (var attempt = 0; attempt < 3; attempt++) {
          if (epoch != _epoch ||
              !state.enabled ||
              value.owner != repository.userId) {
            break;
          }
          String? error;
          try {
            final result = await repository.checkpoint(value);
            result.fold((e) => error = e, (accepted) {
              if (!accepted) {
                _pending.remove(value.id);
                if (_id == value.id) _suppressed = true;
              }
            });
          } catch (_) {
            error = 'Could not save listening checkpoint.';
          }
          if (epoch != _epoch || isClosed || value.owner != repository.userId) {
            break;
          }
          if (error == null) {
            _failures = 0;
            emit(TrackingStatus(state.enabled));
            break;
          }
          emit(TrackingStatus(state.enabled, error));
          if (error == historyUnavailable) {
            _blocked = true;
            _pending.clear();
            break;
          }
          if (attempt == 2) {
            if (++_failures >= 3) {
              _blocked = true;
              _pending.clear();
              emit(TrackingStatus(state.enabled,
                  'Recording paused after repeated errors. Use Retry recording.'));
            }
          }
          if (attempt < 2) await delay(Duration(seconds: 2 << attempt));
        }
      }
    } finally {
      _sending = false;
    }
  }

  @override
  Future<void> close() async {
    discard();
    await _auth?.cancel();
    return super.close();
  }
}
