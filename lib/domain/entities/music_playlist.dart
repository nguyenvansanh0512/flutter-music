import 'song_entity.dart';

class MusicPlaylist {
  final String id, name, description;
  final int count, revision;
  final DateTime createdAt, updatedAt;
  const MusicPlaylist(
      {required this.id,
      required this.name,
      this.description = '',
      this.count = 0,
      this.revision = 0,
      required this.createdAt,
      required this.updatedAt});
}

class PlaylistItem {
  final String id;
  final int position;
  final SongEntity song;
  const PlaylistItem(this.id, this.position, this.song);
}

class PlaylistPage {
  final List<MusicPlaylist> playlists;
  final bool hasMore;
  const PlaylistPage(this.playlists, {this.hasMore = false});
}

class PlaylistDetail {
  final MusicPlaylist playlist;
  final List<PlaylistItem> items;
  final bool hasMore;
  final String? warning;
  const PlaylistDetail(this.playlist, this.items,
      {this.hasMore = false, this.warning});
}

enum LibrarySort { updated, created, name }
