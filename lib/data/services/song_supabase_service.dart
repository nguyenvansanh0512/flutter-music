import 'package:dartz/dartz.dart';
import 'package:spotify/data/models/song_model.dart';
import 'package:spotify/data/repositories/favorites_repository_impl.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:spotify/domain/repositories/favorites_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract class SongSupabaseService {
  Future<Either> getNewsSongs();
  Future<Either> getPlayList();
  Future<Either> addOrRemoveFavoriteSong(String songId);
  Future<bool> isFavoriteSong(String songId);
  Future<Either> getUserFavoriteSongs();
  Future<Either> searchSongs(String query);
}

class SongSupabaseServiceImpl extends SongSupabaseService {
  final SupabaseClient _supabase;
  final FavoritesRepository _favorites;
  Future<Either>? _inFlight;
  SongSupabaseServiceImpl(
      {SupabaseClient? client, FavoritesRepository? favorites})
      : _supabase = client ?? Supabase.instance.client,
        _favorites = favorites ?? FavoritesRepositoryImpl(client: client);
  // Optional 007 relation IDs are returned when present; pre-007 remains readable.
  static const fields = '*';
  @override
  Future<Either> getNewsSongs() async {
    final result = await getPlayList();
    return result.map((songs) => (songs as List<SongEntity>).take(3).toList());
  }

  @override
  Future<Either> getPlayList() {
    return _inFlight ??= _loadCatalog().whenComplete(() => _inFlight = null);
  }

  Future<Either> _loadCatalog() async {
    try {
      final rows = await _supabase
          .from('Songs')
          .select(fields)
          .order('releaseDate', ascending: false)
          .limit(50);
      return Right(
          rows.map((row) => SongModel.fromJson(row).toEntity()).toList());
    } catch (_) {
      return const Left('Could not load songs. Please retry.');
    }
  }

  @override
  Future<Either> searchSongs(String query) async {
    if (query.trim().isEmpty) return Right(<SongEntity>[]);
    try {
      final pattern = query
          .trim()
          .replaceAll(r'\', r'\\')
          .replaceAll('"', r'\"')
          .replaceAll('%', r'\%')
          .replaceAll('_', r'\_');
      final rows = await _supabase
          .from('Songs')
          .select(fields)
          .or('title.ilike."%$pattern%",artist.ilike."%$pattern%"')
          .order('releaseDate', ascending: false)
          .limit(50);
      return Right(
          rows.map((row) => SongModel.fromJson(row).toEntity()).toList());
    } catch (_) {
      return const Left('Could not search songs. Please retry.');
    }
  }

  @override
  Future<Either> addOrRemoveFavoriteSong(String songId) async {
    final identity = SongIdentity.fromLegacy(songId);
    final result = await _favorites.getKeys();
    return result.fold(
        (error) => Left(error),
        (keys) =>
            _favorites.setFavorite(identity, !keys.contains(identity.key)));
  }

  @override
  Future<bool> isFavoriteSong(String songId) async {
    final result = await _favorites.getKeys();
    return result.fold((_) => false,
        (keys) => keys.contains(SongIdentity.fromLegacy(songId).key));
  }

  @override
  Future<Either> getUserFavoriteSongs() async {
    final result = await _favorites.getPage();
    return result.map((page) => page.songs);
  }
}
