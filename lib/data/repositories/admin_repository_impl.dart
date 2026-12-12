import 'dart:typed_data';
import 'package:dartz/dartz.dart';
import 'package:spotify/data/models/song_request.dart';
import 'package:spotify/data/services/admin_supabase_service.dart';
import 'package:spotify/domain/repositories/admin_repository.dart';
import 'package:spotify/service_locator.dart';

class AdminRepositoryImpl extends AdminRepository {
  @override
  Future<Either<String, bool>> discardPendingUploads(List<String> urls) =>
      sl<AdminSupabaseService>().discardPendingUploads(urls);
  @override
  Future<Either> getAllSongs() async {
    return await sl<AdminSupabaseService>().getAllSongs();
  }

  @override
  Future<Either> addSong(CreateSongRequest request) async {
    return await sl<AdminSupabaseService>().addSong(request);
  }

  @override
  Future<Either> updateSong(UpdateSongRequest request) async {
    return await sl<AdminSupabaseService>().updateSong(request);
  }

  @override
  Future<Either> deleteSong(String songId) async {
    return await sl<AdminSupabaseService>().deleteSong(songId);
  }

  @override
  Future<Either<String, String>> uploadSongFile(
      Uint8List fileBytes, String fileName) async {
    return await sl<AdminSupabaseService>().uploadSongFile(fileBytes, fileName);
  }

  @override
  Future<Either<String, String>> uploadCoverImage(
      Uint8List fileBytes, String fileName) async {
    return await sl<AdminSupabaseService>()
        .uploadCoverImage(fileBytes, fileName);
  }

  @override
  Future<Either<String, String>> uploadLyricsFile(
      Uint8List fileBytes, String fileName) async {
    return await sl<AdminSupabaseService>()
        .uploadLyricsFile(fileBytes, fileName);
  }

  @override
  Future<bool> isAdmin(String email) {
    return sl<AdminSupabaseService>().isAdmin(email);
  }
}
