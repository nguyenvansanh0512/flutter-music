import 'package:dartz/dartz.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:spotify/domain/repositories/favorites_repository.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:spotify/domain/entities/favorite_page.dart';
import 'package:spotify/data/models/song_model.dart';
import 'package:spotify/data/services/jamendo_api_service.dart';

class FavoritesRepositoryImpl implements FavoritesRepository {
  final SupabaseClient client;
  final JamendoApiService jamendo;
  final Duration readTimeout;
  FavoritesRepositoryImpl(
      {SupabaseClient? client,
      JamendoApiService? jamendo,
      this.readTimeout = const Duration(seconds: 15)})
      : client = client ?? Supabase.instance.client,
        jamendo = jamendo ?? JamendoApiService();
  @override
  String? get userId => client.auth.currentUser?.id;
  @override
  Stream<String?> get userChanges => client.auth.onAuthStateChange
      .map((event) => event.session?.user.id)
      .distinct();

  String _error(Object error) {
    if (error is PostgrestException &&
        ['42703', 'PGRST204', 'PGRST200'].contains(error.code)) {
      return 'Favorites require database migration 003. Ask the project owner to apply it.';
    }
    return 'Could not update/load favorites. Please retry.';
  }

  @override
  Future<Either<String, Set<String>>> getKeys() async {
    final user = userId;
    if (user == null) return const Left('Sign in to use favorites.');
    try {
      final keys = <String>{};
      for (var offset = 0;; offset += 500) {
        if (userId != user) {
          return const Left('Session changed. Reload favorites.');
        }
        final rows = await client
            .from('Favorites')
            .select('source,source_id')
            .eq('user_id', user)
            .order('id')
            .range(offset, offset + 499)
            .timeout(readTimeout);
        for (final row in rows) {
          final source = SongSource.values.byName(row['source'] as String);
          keys.add(SongIdentity(source, row['source_id'] as String).key);
        }
        if (rows.length < 500) break;
      }
      if (userId != user) {
        return const Left('Session changed. Reload favorites.');
      }
      return Right(keys);
    } catch (e) {
      return Left(_error(e));
    }
  }

  @override
  Future<Either<String, bool>> setFavorite(
      SongIdentity identity, bool desired) async {
    final user = userId;
    if (user == null) return const Left('Sign in to use favorites.');
    if (!identity.isValid) return const Left('Invalid song identity.');
    try {
      if (desired) {
        await client.from('Favorites').upsert({
          'user_id': user,
          'source': identity.source.name,
          'source_id': identity.sourceId,
          'song_id':
              identity.source == SongSource.supabase ? identity.sourceId : null,
        }, onConflict: 'user_id,source,source_id', ignoreDuplicates: true);
      } else {
        await client
            .from('Favorites')
            .delete()
            .eq('user_id', user)
            .eq('source', identity.source.name)
            .eq('source_id', identity.sourceId);
      }
      return Right(desired);
    } catch (e) {
      return Left(_error(e));
    }
  }

  @override
  Future<Either<String, FavoritePage>> getPage(
      {int offset = 0, int limit = 50}) async {
    final user = userId;
    if (user == null) return const Left('Sign in to see favorites.');
    if (limit < 1 || limit > 50 || offset < 0) {
      return const Left('Invalid favorite page.');
    }
    try {
      final rows = await client
          .from('Favorites')
          .select('source,source_id,added_date,song:Songs(*)')
          .eq('user_id', user)
          .order('added_date', ascending: false)
          .order('id', ascending: false)
          .range(offset, offset + limit)
          .timeout(readTimeout);
      final page = rows.take(limit).toList();
      if (userId != user) {
        return const Left('Session changed. Reload favorites.');
      }
      final ids = page
          .where((row) => row['source'] == 'jamendo')
          .map((row) => row['source_id'] as String)
          .toSet()
          .toList();
      final external = <String, SongEntity>{};
      String? warning;
      if (ids.isNotEmpty) {
        final result = await jamendo.getByIds(ids);
        result.fold((error) => warning = error, (tracks) {
          for (final song in tracks) {
            external[song.sourceId] = song;
          }
        });
      }
      final songs = <SongEntity>[];
      for (final row in page) {
        final source = SongSource.values.byName(row['source'] as String);
        final id = row['source_id'] as String;
        SongEntity? song;
        if (source == SongSource.supabase && row['song'] is Map) {
          song =
              SongModel.fromJson(Map<String, dynamic>.from(row['song'] as Map))
                  .toEntity();
        } else if (source == SongSource.jamendo) {
          song = external[id];
        }
        songs.add((song ??
                SongEntity(
                  title: '${source.name} track $id (unavailable)',
                  artist: 'Unavailable',
                  duration: 0,
                  releaseDate: DateTime.utc(1970),
                  isFavorite: true,
                  songId: source == SongSource.jamendo ? 'jamendo:$id' : id,
                  url: '',
                  source: source,
                  available: false,
                  sourceUrl: source == SongSource.jamendo
                      ? 'https://www.jamendo.com/track/$id'
                      : null,
                  unavailableReason: warning ?? 'Track no longer available.',
                ))
            .withFavorite(true));
      }
      if (userId != user) {
        return const Left('Session changed. Reload favorites.');
      }
      return Right(
          FavoritePage(songs, hasMore: rows.length > limit, warning: warning));
    } catch (e) {
      return Left(_error(e));
    }
  }
}
