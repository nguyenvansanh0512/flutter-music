import 'package:dartz/dartz.dart';
import 'package:spotify/data/services/jamendo_api_service.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:spotify/domain/repositories/jamendo_repository.dart';

class JamendoRepositoryImpl
    implements JamendoRepository, PagedJamendoRepository {
  final JamendoApiService service;
  JamendoRepositoryImpl(this.service);

  @override
  Future<Either<String, List<SongEntity>>> getTracks({String query = ''}) =>
      service.getTracks(query: query);
  @override
  Future<Either<String, List<SongEntity>>> getPage(
          {String query = '', int offset = 0}) =>
      service.getTracks(query: query, offset: offset);
}
