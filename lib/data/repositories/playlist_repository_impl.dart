import 'package:dartz/dartz.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:spotify/domain/entities/music_playlist.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:spotify/domain/repositories/playlist_repository.dart';
import 'package:spotify/domain/usecases/playlist_actions.dart';
import '../models/song_model.dart';
import '../services/jamendo_api_service.dart';

class PlaylistRepositoryImpl implements PlaylistRepository {
  final SupabaseClient client;
  final JamendoApiService jamendo;
  final Duration readTimeout;
  PlaylistRepositoryImpl(
      {required this.client,
      required this.jamendo,
      this.readTimeout = const Duration(seconds: 20)});
  @override
  String? get userId => client.auth.currentUser?.id;
  @override
  Stream<String?> get userChanges => client.auth.onAuthStateChange
      .map((event) => event.session?.user.id)
      .distinct();
  static const _summary =
      'id,name,description,revision,created_at,updated_at,playlist_songs(count)';
  static const _items = 'id,position,source,source_id,song:Songs(*)';
  MusicPlaylist _playlist(Map<String, dynamic> row) => MusicPlaylist(
      id: row['id'] as String,
      name: row['name'] as String,
      description: row['description'] as String? ?? '',
      revision: (row['revision'] as num).toInt(),
      count:
          ((row['playlist_songs'] as List?)?.firstOrNull?['count'] as num? ?? 0)
              .toInt(),
      createdAt: DateTime.parse(row['created_at'] as String),
      updatedAt: DateTime.parse(row['updated_at'] as String));
  String _error(Object e) {
    if (e is PostgrestException) {
      if (['42P01', '42703', 'PGRST202', 'PGRST204', 'PGRST205', 'PGRST200']
          .contains(e.code)) {
        return 'Playlists are not ready. Ask the project owner to apply migration 006 and VERIFY_006.sql.';
      }
      if (e.code == '40001' || e.code == '40P01') {
        return 'Playlist changed. Refresh and try again.';
      }
      if (e.code == '42501') return 'Playlist access denied. Sign in again.';
      if (e.code == '23503') {
        return 'Playlist or native track no longer exists. Refresh.';
      }
    }
    return 'Could not load/save playlist. Check connection and retry.';
  }

  Future<Either<String, T>> _call<T>(Future<T> Function(String user) run,
      {bool readOnly = false}) async {
    final user = userId;
    if (user == null) return const Left('Sign in to use Your Library.');
    try {
      final operation = run(user);
      final value =
          await (readOnly ? operation.timeout(readTimeout) : operation);
      if (user != userId) {
        return const Left('Session changed. Reopen Your Library.');
      }
      return Right(value);
    } catch (e) {
      return Left(_error(e));
    }
  }

  @override
  Future<Either<String, PlaylistPage>> list(
          {String search = '',
          LibrarySort sort = LibrarySort.updated,
          int offset = 0}) =>
      _call((user) async {
        if (offset < 0 || search.runes.length > 100) {
          throw const FormatException();
        }
        var query =
            client.from('playlists').select(_summary).eq('user_id', user);
        if (search.trim().isNotEmpty) {
          final literal = search
              .trim()
              .replaceAll('\\', '\\\\')
              .replaceAll('%', r'\%')
              .replaceAll('_', r'\_');
          query = query.ilike('name', '%$literal%');
        }
        final rows = await query
            .order(
                switch (sort) {
                  LibrarySort.name => 'name',
                  LibrarySort.created => 'created_at',
                  LibrarySort.updated => 'updated_at'
                },
                ascending: sort == LibrarySort.name)
            .order('id')
            .range(offset, offset + 30);
        return PlaylistPage(rows.take(30).map(_playlist).toList(),
            hasMore: rows.length > 30);
      }, readOnly: true);
  Future<MusicPlaylist> _get(String id, String user) async =>
      _playlist(await client
          .from('playlists')
          .select(_summary)
          .eq('id', id)
          .eq('user_id', user)
          .single());
  SongEntity _reference(Map<String, dynamic> row) {
    final source = SongSource.values.byName(row['source'] as String);
    final id = row['source_id'] as String;
    if (source == SongSource.supabase && row['song'] is Map) {
      return SongModel.fromJson(Map<String, dynamic>.from(row['song'] as Map))
          .toEntity();
    }
    return SongEntity(
        title: '${source.name} track $id',
        artist: 'Metadata unavailable',
        duration: 0,
        releaseDate: DateTime.utc(1970),
        isFavorite: false,
        songId: source == SongSource.jamendo ? 'jamendo:$id' : id,
        url: '',
        source: source,
        available: false,
        unavailableReason: 'Track metadata is unavailable.',
        sourceUrl: source == SongSource.jamendo
            ? 'https://www.jamendo.com/track/$id'
            : null);
  }

  @override
  Future<Either<String, PlaylistDetail>> detail(String id, {int offset = 0}) =>
      _call((user) async {
        if (offset < 0) throw const FormatException();
        final playlist = await _get(id, user);
        final rows = await client
            .from('playlist_songs')
            .select(_items)
            .eq('playlist_id', id)
            .order('position')
            .range(offset, offset + 50);
        final page = rows.take(50).toList();
        final ids = page
            .where((row) => row['source'] == 'jamendo')
            .map((row) => row['source_id'] as String)
            .toList();
        final external = <String, SongEntity>{};
        String? warning;
        if (ids.isNotEmpty && user == userId) {
          final result = await jamendo.getByIds(ids);
          result.fold((error) => warning = error, (songs) {
            for (final song in songs) {
              external[song.sourceId] = song;
            }
          });
        }
        // Detect changes during metadata fetch; do not combine different snapshots.
        final after = await _get(id, user);
        if (after.revision != playlist.revision) {
          throw const PostgrestException(
              message: 'Playlist changed', code: '40001');
        }
        return PlaylistDetail(
            after,
            page
                .map((row) => PlaylistItem(
                    row['id'] as String,
                    (row['position'] as num).toInt(),
                    external[row['source'] == 'jamendo'
                            ? row['source_id']
                            : null] ??
                        _reference(row)))
                .toList(),
            hasMore: rows.length > 50,
            warning: warning);
      }, readOnly: true);
  @override
  Future<Either<String, MusicPlaylist>> create(
      String name, String description) {
    final error = PlaylistActions.validate(name, description);
    if (error != null) return Future.value(Left(error));
    return _call((user) async => _playlist(await client
        .from('playlists')
        .insert({'name': name.trim(), 'description': description.trim()})
        .select(_summary)
        .single()));
  }

  @override
  Future<Either<String, bool>> update(
      String id, String name, String description) {
    final error = PlaylistActions.validate(name, description);
    if (error != null) return Future.value(Left(error));
    return _call((user) async {
      final rows = await client
          .from('playlists')
          .update({'name': name.trim(), 'description': description.trim()})
          .eq('id', id)
          .eq('user_id', user)
          .select('id');
      if (rows.isEmpty) {
        throw const PostgrestException(message: 'Denied', code: '42501');
      }
      return true;
    });
  }

  @override
  Future<Either<String, bool>> delete(String id) => _call((user) async {
        final rows = await client
            .from('playlists')
            .delete()
            .eq('id', id)
            .eq('user_id', user)
            .select('id');
        if (rows.isEmpty) {
          throw const PostgrestException(message: 'Denied', code: '42501');
        }
        return true;
      });
  @override
  Future<Either<String, bool>> add(String id, SongIdentity song) {
    if (!song.isValid) {
      return Future.value(const Left('Invalid song identity.'));
    }
    return _call((user) async {
      await client.rpc('playlist_add_song', params: {
        'p_playlist': id,
        'p_source': song.source.name,
        'p_source_id': song.sourceId
      });
      return true;
    });
  }

  @override
  Future<Either<String, bool>> remove(String id, String item) =>
      _call((user) async {
        await client.rpc('playlist_remove_song',
            params: {'p_playlist': id, 'p_item': item});
        return true;
      });
  @override
  Future<Either<String, bool>> reorder(
          String id, List<String> items, int revision) =>
      _call((user) async {
        await client.rpc('playlist_reorder', params: {
          'p_playlist': id,
          'p_items': items,
          'p_revision': revision
        });
        return true;
      });
  @override
  Future<Either<String, Set<String>>> memberships(SongIdentity song) =>
      _call((user) async {
        final result = <String>{};
        for (var offset = 0;; offset += 500) {
          if (user != userId) throw const FormatException();
          final rows = await client
              .from('playlist_songs')
              .select('id,playlist_id')
              .eq('source', song.source.name)
              .eq('source_id', song.sourceId)
              .order('id')
              .range(offset, offset + 499);
          result.addAll(rows.map((row) => row['playlist_id'] as String));
          if (rows.length < 500) break;
        }
        return result;
      }, readOnly: true);
  @override
  Future<Either<String, List<SongEntity>>> playbackSongs(String id) =>
      _call((user) async {
        final before = await _get(id, user);
        final songs = <SongEntity>[];
        for (var offset = 0;; offset += 500) {
          if (user != userId) throw const FormatException();
          final rows = await client
              .from('playlist_songs')
              .select(_items)
              .eq('playlist_id', id)
              .order('position')
              .range(offset, offset + 499);
          songs.addAll(rows.map(_reference));
          if (rows.length < 500) break;
        }
        if ((await _get(id, user)).revision != before.revision) {
          throw const PostgrestException(
              message: 'Playlist changed', code: '40001');
        }
        return songs;
      }, readOnly: true);
}
