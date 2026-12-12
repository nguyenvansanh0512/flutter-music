import 'dart:typed_data';
import 'dart:math';
import 'package:spotify/domain/entities/admin_media.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:spotify/data/models/song_model.dart';
import 'package:spotify/data/models/song_request.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract class AdminSupabaseService {
  Future<Either> getAllSongs();
  Future<Either<String, bool>> discardPendingUploads(List<String> urls);
  Future<Either> addSong(CreateSongRequest request);
  Future<Either> updateSong(UpdateSongRequest request);
  Future<Either> deleteSong(String songId);
  Future<Either<String, String>> uploadSongFile(
      Uint8List fileBytes, String fileName);
  Future<Either<String, String>> uploadCoverImage(
      Uint8List fileBytes, String fileName);
  Future<Either<String, String>> uploadLyricsFile(
      Uint8List fileBytes, String fileName);
  Future<bool> isAdmin(String email);
}

class AdminSupabaseServiceImpl extends AdminSupabaseService {
  String _newPath(String name) {
    final random = Random.secure();
    final key = List.generate(
            24, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'))
        .join();
    final ext =
        name.split('.').last.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
    return '$key.${ext.isEmpty ? 'bin' : ext}';
  }

  final SupabaseClient _supabase;
  AdminSupabaseServiceImpl({SupabaseClient? client})
      : _supabase = client ?? Supabase.instance.client;

  bool _definitiveRejection(Object error) =>
      error is PostgrestException &&
      (RegExp(r'^[0-9A-Z]{5}$').hasMatch(error.code ?? '') ||
          ['PGRST116', 'PGRST204', 'PGRST205'].contains(error.code));

  void _markCommitted(List<String?> urls) {
    for (final url in urls) {
      _pendingUploads.remove(url);
    }
  }

  @override
  Future<Either<String, bool>> discardPendingUploads(List<String> urls) async {
    var failures = 0;
    for (final url in urls.toSet()) {
      final asset = _pendingUploads[url];
      if (asset == null) {
        continue; // Never delete existing/external/unowned objects.
      }
      try {
        final escaped = url.replaceAll(r'\', r'\\').replaceAll('"', r'\"');
        final used = await _supabase
            .from('Songs')
            .select('id')
            .or('url.eq."$escaped",coverUrl.eq."$escaped",lyricsUrl.eq."$escaped"')
            .limit(1);
        if (used.isEmpty) {
          await _supabase.storage.from(asset.bucket).remove([asset.path]);
        }
        _pendingUploads.remove(url);
      } catch (_) {
        failures++;
      }
    }
    return failures == 0
        ? const Right(true)
        : const Left(
            'Some staged files could not be cleaned up. Review Storage as Admin; no existing song files were removed.');
  }

  final _pendingUploads = <String, ({String bucket, String path})>{};

  // Read from environment variables
  String get _storageBucket => dotenv.env['SONGS_BUCKET'] ?? 'songs';
  String get _coverBucket => dotenv.env['COVERS_BUCKET'] ?? 'song-covers';
  String get _lyricsBucket => dotenv.env['LYRICS_BUCKET'] ?? 'lyrics';

  @override
  Future<bool> isAdmin(String email) async {
    if (_supabase.auth.currentUser == null) return false;
    final owner = _supabase.auth.currentUser!.id;
    try {
      return await _supabase.rpc('is_admin') == true &&
          _supabase.auth.currentUser?.id == owner;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<Either<String, String>> uploadSongFile(
      Uint8List fileBytes, String fileName) async {
    try {
      // Generate unique file name with sanitized original name
      final uniqueFileName = _newPath(fileName);

      // Upload file bytes to Supabase Storage
      await _supabase.storage.from(_storageBucket).uploadBinary(
          uniqueFileName, fileBytes,
          fileOptions: FileOptions(
              contentType: AdminMedia.mime(fileName), upsert: false));

      // Get public URL
      final publicUrl =
          _supabase.storage.from(_storageBucket).getPublicUrl(uniqueFileName);

      _pendingUploads[publicUrl] =
          (bucket: _storageBucket, path: uniqueFileName);
      return Right(publicUrl);
    } catch (e) {
      return const Left(
          'Audio upload failed. Check bucket limits and Admin permission.');
    }
  }

  @override
  Future<Either<String, String>> uploadCoverImage(
      Uint8List fileBytes, String fileName) async {
    try {
      // Generate unique file name
      final uniqueFileName = _newPath(fileName);

      // Upload image bytes to Supabase Storage
      await _supabase.storage.from(_coverBucket).uploadBinary(
            uniqueFileName,
            fileBytes,
            fileOptions: FileOptions(
              contentType: fileName.toLowerCase().endsWith('.png')
                  ? 'image/png'
                  : fileName.toLowerCase().endsWith('.webp')
                      ? 'image/webp'
                      : 'image/jpeg',
              upsert: false,
            ),
          );

      // Get public URL
      final publicUrl =
          _supabase.storage.from(_coverBucket).getPublicUrl(uniqueFileName);
      _pendingUploads[publicUrl] = (bucket: _coverBucket, path: uniqueFileName);

      return Right(publicUrl);
    } catch (e) {
      return const Left(
          'Cover upload failed. Check bucket limits and Admin permission.');
    }
  }

  @override
  Future<Either<String, String>> uploadLyricsFile(
      Uint8List fileBytes, String fileName) async {
    try {
      // Generate unique file name with sanitized original name
      final uniqueFileName = _newPath(fileName);

      // Upload lyrics file bytes to Supabase Storage with UTF-8 charset
      await _supabase.storage.from(_lyricsBucket).uploadBinary(
            uniqueFileName,
            fileBytes,
            fileOptions: const FileOptions(
              contentType: 'text/plain; charset=utf-8',
              upsert: false,
            ),
          );

      // Get public URL
      final publicUrl =
          _supabase.storage.from(_lyricsBucket).getPublicUrl(uniqueFileName);
      _pendingUploads[publicUrl] =
          (bucket: _lyricsBucket, path: uniqueFileName);

      return Right(publicUrl);
    } catch (e) {
      return const Left(
          'Lyrics upload failed. Check bucket limits and Admin permission.');
    }
  }

  @override
  Future<Either> getAllSongs() async {
    try {
      List<SongEntity> songs = [];
      var data = await _supabase
          .from('Songs')
          .select()
          .order('releaseDate', ascending: false);

      for (var element in data) {
        var songModel = SongModel.fromJson(element);
        songModel.isFavorite = false;
        songModel.songId = element['id'].toString();
        songs.add(songModel.toEntity());
      }
      return Right(songs);
    } catch (e) {
      return Left('An error occurred: ${e.toString()}');
    }
  }

  @override
  Future<Either> addSong(CreateSongRequest request) async {
    try {
      if (request.catalog != null) {
        await _supabase.rpc('catalog_save_song', params: {
          'p_data': request.toJson(),
          'p_genres': request.catalog!.genres.map((g) => g.id).toList(),
          'p_id': null
        });
      } else {
        await _supabase.from('Songs').insert(request.toJson());
      }
      _markCommitted([request.url, request.coverUrl, request.lyricsUrl]);
      return const Right('Song added successfully');
    } catch (e) {
      return Left(_definitiveRejection(e)
          ? 'Could not save song: database rejected the request.'
          : 'Save status unknown. Refresh Dashboard before retrying; uploaded files were retained.');
    }
  }

  @override
  Future<Either> updateSong(UpdateSongRequest request) async {
    try {
      if (request.catalog != null) {
        await _supabase.rpc('catalog_save_song', params: {
          'p_data': request.toJson(),
          'p_genres': request.catalog!.genres.map((g) => g.id).toList(),
          'p_id': request.id
        });
      } else {
        await _supabase
            .from('Songs')
            .update(request.toJson())
            .eq('id', request.id)
            .select('id')
            .single();
      }
      _markCommitted([request.url, request.coverUrl, request.lyricsUrl]);
      return const Right('Song updated successfully');
    } catch (e) {
      return Left(_definitiveRejection(e)
          ? 'Could not save song: database rejected the request.'
          : 'Save status unknown. Refresh Dashboard before retrying; uploaded files were retained.');
    }
  }

  @override
  Future<Either> deleteSong(String songId) async {
    try {
      await _supabase
          .from('Songs')
          .delete()
          .eq('id', songId)
          .select('id')
          .single();
      return const Right(
          'Song removed. Existing Storage files are retained for manual review.');
    } catch (e) {
      return const Left(
          'Delete status could not be confirmed. Refresh before retrying. Storage files were retained.');
    }
  }
}
