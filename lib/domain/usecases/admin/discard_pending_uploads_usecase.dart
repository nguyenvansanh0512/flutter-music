import 'package:dartz/dartz.dart';
import 'package:spotify/domain/repositories/admin_repository.dart';
import 'package:spotify/service_locator.dart';

class DiscardPendingUploadsUseCase {
  Future<Either<String, bool>> call(List<String> urls) =>
      sl<AdminRepository>().discardPendingUploads(urls);
}
