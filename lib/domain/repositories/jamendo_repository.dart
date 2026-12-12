import 'package:dartz/dartz.dart';
import 'package:spotify/domain/entities/song_entity.dart';

abstract class JamendoRepository {
  Future<Either<String, List<SongEntity>>> getTracks({String query = ''});
}

abstract class PagedJamendoRepository {
  Future<Either<String, List<SongEntity>>> getPage(
      {String query = '', int offset = 0});
}
