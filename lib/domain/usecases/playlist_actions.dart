import 'package:dartz/dartz.dart';
import '../entities/music_playlist.dart';
import '../repositories/playlist_repository.dart';

// Validation shared by create/edit UI and repository; other operations are
// already expressed by the repository, without one forwarding class per method.
class PlaylistActions {
  final PlaylistRepository repository;
  const PlaylistActions(this.repository);
  static String? validate(String name, String description) {
    if (name.trim().isEmpty || name.trim().runes.length > 100) {
      return 'Name must contain 1–100 characters.';
    }
    if (description.trim().runes.length > 1000) {
      return 'Description must contain at most 1000 characters.';
    }
    return null;
  }

  Future<Either<String, MusicPlaylist>> create(
      String name, String description) {
    final error = validate(name, description);
    return error == null
        ? repository.create(name.trim(), description.trim())
        : Future.value(Left(error));
  }

  Future<Either<String, bool>> update(
      String id, String name, String description) {
    final error = validate(name, description);
    return error == null
        ? repository.update(id, name.trim(), description.trim())
        : Future.value(Left(error));
  }
}
