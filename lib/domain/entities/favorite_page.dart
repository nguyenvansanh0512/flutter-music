import 'song_entity.dart';

class FavoritePage {
  final List<SongEntity> songs;
  final bool hasMore;
  final String? warning;
  FavoritePage(this.songs, {this.hasMore = false, this.warning});
}
