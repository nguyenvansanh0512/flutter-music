import 'package:dartz/dartz.dart';
import '../entities/music_playlist.dart';
import '../entities/song_entity.dart';

abstract class PlaylistRepository {
  String? get userId;
  Stream<String?> get userChanges;
  Future<Either<String, PlaylistPage>> list(
      {String search = '',
      LibrarySort sort = LibrarySort.updated,
      int offset = 0});
  Future<Either<String, PlaylistDetail>> detail(String id, {int offset = 0});
  Future<Either<String, MusicPlaylist>> create(String name, String description);
  Future<Either<String, bool>> update(
      String id, String name, String description);
  Future<Either<String, bool>> delete(String id);
  Future<Either<String, bool>> add(String id, SongIdentity song);
  Future<Either<String, bool>> remove(String id, String item);
  Future<Either<String, bool>> reorder(
      String id, List<String> items, int revision);
  Future<Either<String, Set<String>>> memberships(SongIdentity song);
  // References only for Jamendo; selected entry is refreshed by the Global Player.
  Future<Either<String, List<SongEntity>>> playbackSongs(String id);
}
