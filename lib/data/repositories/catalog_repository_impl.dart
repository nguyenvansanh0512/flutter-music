import 'package:dartz/dartz.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:spotify/domain/entities/catalog.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:spotify/domain/repositories/catalog_repository.dart';
import '../models/song_model.dart';
import '../models/jamendo_track_model.dart';
import '../services/jamendo_api_service.dart';

class CatalogRepositoryImpl implements CatalogRepository {
  final SupabaseClient client;
  final JamendoApiService jamendo;
  final Duration readTimeout;
  final _pending = <String, Future<Either<String, CatalogPage>>>{};
  CatalogRepositoryImpl(
      {required this.client,
      required this.jamendo,
      this.readTimeout = const Duration(seconds: 15)});
  static String pattern(String value) => value
      .trim()
      .replaceAll(r'\', r'\\')
      .replaceAll('"', r'\"')
      .replaceAll('%', r'\%')
      .replaceAll('_', r'\_');
  @override
  Future<Either<String, CatalogPage>> load(CatalogQuery q) {
    final owner = client.auth.currentUser?.id;
    final key = '$owner:${q.key}';
    return _pending[key] ??= _load(q).whenComplete(() {
      _pending.remove(key);
    });
  }

  Future<Either<String, CatalogPage>> _load(CatalogQuery q) async {
    if (q.term.length > 120 ||
        RegExp(r'[\x00-\x1f]').hasMatch(q.term) ||
        q.offset < 0 ||
        q.offset > 1000) {
      return const Left('Invalid catalog search/page.');
    }
    for (final id in [q.id, q.artistId, q.albumId]) {
      if (id != null && CatalogEntry.validId(q.source, id) == null) {
        return const Left('Invalid catalog identity.');
      }
    }
    try {
      return q.source == SongSource.jamendo
          ? await _remote(q)
          : Right(await _native(q).timeout(readTimeout));
    } catch (e) {
      if (e is PostgrestException &&
          ['42P01', '42703', 'PGRST200', 'PGRST204', 'PGRST205']
              .contains(e.code)) {
        return const Left(
            'Local catalog requires migration 007. Existing music, favorites and playlists remain available.');
      }
      return const Left('Could not load catalog. Check connection and retry.');
    }
  }

  Future<CatalogPage> _native(CatalogQuery q) async {
    if (q.kind == CatalogKind.songs) {
      var query = client
          .from('Songs')
          .select(q.genreId == null ? '*' : '*,song_genres!inner(genre_id)');
      if (q.artistId != null) query = query.eq('artist_id', q.artistId!);
      if (q.albumId != null) query = query.eq('album_id', q.albumId!);
      if (q.genreId != null) {
        query = query.eq('song_genres.genre_id', q.genreId!);
      }
      if (q.term.trim().isNotEmpty) {
        final p = pattern(q.term);
        query = query
            .or('title.ilike."%$p%",artist.ilike."%$p%",album.ilike."%$p%"');
      }
      final rows = await query
          .order(q.albumId != null ? 'track_number' : 'releaseDate',
              ascending: q.albumId != null)
          .order('id', ascending: true)
          .range(q.offset, q.offset + 20);
      return CatalogPage(
          songs: rows
              .take(20)
              .map((r) => SongModel.fromJson(r).toEntity())
              .toList(),
          hasMore: rows.length > 20);
    }
    var query = client.from(q.kind.name).select(
        q.kind == CatalogKind.genres && q.mode != 'manage'
            ? '*,song_genres!inner(song_id)'
            : '*');
    if (q.id != null) query = query.eq('id', q.id!);
    if (q.artistId != null) query = query.eq('artist_id', q.artistId!);
    final field = q.kind == CatalogKind.albums ? 'title' : 'name';
    if (q.term.trim().isNotEmpty) {
      query = query.ilike(field, '%${pattern(q.term)}%');
    }
    final rows = await query
        .order(field)
        .order('id', ascending: true)
        .range(q.offset, q.offset + 20);
    return CatalogPage(
        entries: rows
            .take(20)
            .map((r) => CatalogEntry.fromJson(r, q.source, q.kind))
            .toList(),
        hasMore: rows.length > 20);
  }

  Future<Either<String, CatalogPage>> _remote(CatalogQuery q) async {
    String operation;
    if (q.kind == CatalogKind.genres) {
      return const Left(
          'Jamendo tags are separate from local genres. Submit a tag to discover tracks.');
    }
    if (q.kind == CatalogKind.songs) {
      operation = q.albumId != null
          ? 'album_tracks'
          : q.artistId != null
              ? 'artist_tracks'
              : q.genreId != null
                  ? 'genre'
                  : q.term.trim().isNotEmpty
                      ? 'search'
                      : q.mode;
    } else {
      operation = q.id != null
          ? (q.kind == CatalogKind.artists ? 'artist' : 'album')
          : q.artistId != null
              ? 'artist_albums'
              : q.term.trim().isNotEmpty
                  ? 'search_${q.kind.name}'
                  : q.kind.name;
    }
    final detail = operation == 'artist' || operation == 'album';
    final result = await jamendo.catalog({
      'operation': operation,
      if (!detail) ...{'limit': 20, 'offset': q.offset},
      if (q.id ?? q.albumId ?? q.artistId case final String id) 'id': id,
      if (q.term.trim().isNotEmpty) 'query': q.term.trim(),
      if (q.genreId != null) 'genre': q.genreId,
    });
    return result.map((data) {
      final rows = (data['results'] as List).cast<Map>();
      return CatalogPage(
          songs: q.kind == CatalogKind.songs
              ? rows
                  .map((r) =>
                      JamendoTrackModel.fromJson(Map<String, dynamic>.from(r))
                          .toEntity())
                  .toList()
              : const [],
          entries: q.kind != CatalogKind.songs
              ? rows
                  .map((r) => CatalogEntry.fromJson(
                      Map<String, dynamic>.from(r), q.source, q.kind))
                  .toList()
              : const [],
          hasMore: !detail &&
              q.offset + rows.length < 1020 &&
              (data['has_more'] as bool? ?? rows.length == 20));
    });
  }

  @override
  Future<Either<String, String>> save(
      CatalogKind kind, Map<String, dynamic> fields,
      {String? id}) async {
    if (kind == CatalogKind.songs || client.auth.currentUser == null) {
      return const Left('Admin sign-in required.');
    }
    final allowed = switch (kind) {
      CatalogKind.artists => {'name', 'bio', 'image_url'},
      CatalogKind.albums => {
          'title',
          'description',
          'artist_id',
          'release_date',
          'cover_url'
        },
      CatalogKind.genres => {'name', 'description'},
      _ => <String>{}
    };
    if (fields.keys.any((key) => !allowed.contains(key))) {
      return const Left('Invalid catalog fields.');
    }
    for (final key in ['image_url', 'cover_url']) {
      if (fields[key] != null && CatalogEntry.safeUrl(fields[key]) == null) {
        return const Left('Artwork must be a valid HTTPS URL.');
      }
    }
    final name =
        (fields[kind == CatalogKind.albums ? 'title' : 'name'] as String? ?? '')
            .trim();
    if (name.isEmpty ||
        name.runes.length >
            (kind == CatalogKind.albums
                ? 200
                : kind == CatalogKind.artists
                    ? 120
                    : 100)) {
      return const Left('Enter a valid catalog name.');
    }
    try {
      final row = id == null
          ? await client.from(kind.name).insert(fields).select('id').single()
          : await client
              .from(kind.name)
              .update(fields)
              .eq('id', id)
              .select('id')
              .single();
      return Right(row['id'] as String);
    } catch (e) {
      if (e is PostgrestException &&
          ['42P01', '42703', 'PGRST205'].contains(e.code)) {
        return const Left('Catalog management requires migration 007.');
      }
      return const Left(
          'Catalog was not confirmed saved. Check Admin permissions and refresh before retrying.');
    }
  }
}
