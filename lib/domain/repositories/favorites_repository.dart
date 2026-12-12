import 'package:dartz/dartz.dart';
import 'package:spotify/domain/entities/favorite_page.dart';
import 'package:spotify/domain/entities/song_identity.dart';

abstract class FavoritesRepository {
  String? get userId;
  Stream<String?> get userChanges;
  Future<Either<String, Set<String>>> getKeys();
  Future<Either<String, bool>> setFavorite(SongIdentity identity, bool desired);
  Future<Either<String, FavoritePage>> getPage(
      {int offset = 0, int limit = 50});
}
