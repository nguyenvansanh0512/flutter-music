import 'package:dartz/dartz.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:spotify/domain/repositories/jamendo_repository.dart';

class GetJamendoTracksUseCase {
  final JamendoRepository repository;
  GetJamendoTracksUseCase(this.repository);
  Future<Either<String, List<SongEntity>>> call(
          {String query = '', int offset = 0}) =>
      offset == 0
          ? repository.getTracks(query: query)
          : repository is PagedJamendoRepository
              ? (repository as PagedJamendoRepository)
                  .getPage(query: query, offset: offset)
              : Future.value(const Right([]));
}
