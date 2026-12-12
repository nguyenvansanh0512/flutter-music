import 'package:spotify/domain/entities/song_entity.dart';

sealed class JamendoState {}

class JamendoLoading extends JamendoState {}

class JamendoLoaded extends JamendoState {
  final List<SongEntity> tracks;
  final bool hasMore, loadingMore;
  final String? warning;
  JamendoLoaded(this.tracks,
      {this.hasMore = false, this.loadingMore = false, this.warning});
}

class JamendoError extends JamendoState {
  final String message;
  JamendoError(this.message);
}
