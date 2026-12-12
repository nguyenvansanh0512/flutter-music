import 'package:dartz/dartz.dart';
import '../entities/catalog.dart';

abstract class CatalogRepository {
  Future<Either<String, CatalogPage>> load(CatalogQuery query);
  Future<Either<String, String>> save(
      CatalogKind kind, Map<String, dynamic> fields,
      {String? id});
}
