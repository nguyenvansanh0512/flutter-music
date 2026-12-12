import 'package:spotify/domain/entities/song_entity.dart';

abstract class FavoriteSongsState {}

class FavoriteSongsLoading extends FavoriteSongsState {}

class FavoriteSongsLoaded extends FavoriteSongsState {
  final List<SongEntity> favoriteSongs;
  final bool hasMore, loadingMore;
  final String? warning;
  FavoriteSongsLoaded(
      {required this.favoriteSongs,
      this.hasMore = false,
      this.loadingMore = false,
      this.warning});
}

class FavoriteSongsFailure extends FavoriteSongsState {
  final String message;
  FavoriteSongsFailure({this.message = 'Please retry.'});
}
