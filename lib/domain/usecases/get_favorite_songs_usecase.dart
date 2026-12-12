import 'package:dartz/dartz.dart';
import 'package:spotify/domain/entities/favorite_page.dart';
import 'package:spotify/domain/repositories/favorites_repository.dart';
import 'package:spotify/service_locator.dart';

class GetFavoriteSongsUseCase {
  final FavoritesRepository? repository;
  GetFavoriteSongsUseCase({this.repository});
  Future<Either<String, FavoritePage>> call({int? params}) =>
      (repository ?? sl<FavoritesRepository>()).getPage(offset: params ?? 0);
}
