import 'package:spotify/domain/entities/song_entity.dart';

class QueueEntry {
  final String id;
  final SongEntity song;
  const QueueEntry(this.id, this.song);
}

enum PlaybackRepeat { off, one, all }

abstract class SongPlayerState {}

class SongPlayerLoading extends SongPlayerState {}

class SongPlayerLoaded extends SongPlayerState {
  final Duration position, duration, bufferedPosition;
  final bool isPlaying, isBuffering, isLoading, completed, shuffle, sleepAtEnd;
  final SongEntity? song;
  final List<QueueEntry> queue;
  final int queueIndex;
  final PlaybackRepeat repeat;
  final DateTime? sleepDeadline;
  final String? error;
  final double volume;
  SongPlayerLoaded(
      {required this.position,
      required this.duration,
      required this.isPlaying,
      this.isBuffering = false,
      this.bufferedPosition = Duration.zero,
      this.isLoading = false,
      this.completed = false,
      this.song,
      List<QueueEntry> queue = const [],
      this.queueIndex = -1,
      this.shuffle = false,
      this.repeat = PlaybackRepeat.off,
      this.sleepDeadline,
      this.sleepAtEnd = false,
      this.error,this.volume=0.5})
      : queue = List.unmodifiable(queue);
}

class SongPlayerFailure extends SongPlayerState {
  final String message;
  SongPlayerFailure({this.message = 'An error occurred'});
}
