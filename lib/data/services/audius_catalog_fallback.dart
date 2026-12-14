import 'dart:async';
import 'dart:convert';
import 'package:dartz/dartz.dart';
import 'package:http/http.dart' as http;
import 'package:spotify/data/models/jamendo_track_model.dart';
import 'package:spotify/domain/entities/song_entity.dart';

/// Free, no-key Audius API fallback for full-length music streaming when the
/// Jamendo Edge Function (`music-catalog`) is not deployed or configured.
class AudiusCatalogFallback {
  static const _appName = 'flutter_music';
  static const _alphabet =
      '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz';
  static final _base = BigInt.from(62);

  final http.Client _client;
  final Duration timeout;

  AudiusCatalogFallback({
    http.Client? client,
    this.timeout = const Duration(seconds: 15),
  }) : _client = client ?? http.Client();

  /// Encodes an alphanumeric Audius ID (e.g. `KV0dvPw`) into a 1–19 digit
  /// positive integer string compatible with `JamendoTrackModel` and `validId`.
  static String? encodeId(String? raw) {
    if (raw == null || raw.isEmpty || raw.length > 10) return null;
    var acc = BigInt.one; // sentinel bit preserves leading zeros
    for (var i = 0; i < raw.length; i++) {
      final idx = _alphabet.indexOf(raw[i]);
      if (idx < 0) return null;
      acc = acc * _base + BigInt.from(idx);
    }
    final digits = acc.toString();
    return digits.length <= 20 ? digits : null;
  }

  /// Decodes a numeric ID back to the original Audius alphanumeric ID.
  static String decodeId(String numeric) {
    final parsed = BigInt.tryParse(numeric);
    if (parsed == null || parsed <= BigInt.one) return numeric;
    var acc = parsed;
    final chars = <String>[];
    while (acc > BigInt.one) {
      final rem = (acc % _base).toInt();
      chars.add(_alphabet[rem]);
      acc = acc ~/ _base;
    }
    return chars.reversed.join();
  }

  Future<Either<String, List<SongEntity>>> getTracks({
    String query = '',
    List<String>? ids,
    int offset = 0,
  }) async {
    if (ids != null && ids.isEmpty) return const Right([]);

    if (ids != null) {
      final rawIds = ids.map(decodeId).toList();
      final results = await Future.wait(rawIds.map((rawId) => _fetchData(
          Uri.https('api.audius.co', '/v1/tracks/$rawId',
              {'app_name': _appName}))));
      final tracks = <SongEntity>[];
      for (final res in results) {
        res.fold((_) {}, (data) {
          if (data is Map) {
            final mapped = _mapTrack(Map<String, dynamic>.from(data));
            if (mapped != null) {
              tracks.add(JamendoTrackModel.fromJson(mapped).toEntity());
            }
          }
        });
      }
      return Right(tracks);
    }

    final trimmed = query.trim();
    final uri = trimmed.isEmpty
        ? Uri.https('api.audius.co', '/v1/tracks/trending', {
            'limit': '20',
            'offset': offset.toString(),
            'app_name': _appName,
          })
        : Uri.https('api.audius.co', '/v1/tracks/search', {
            'query': trimmed,
            'limit': '20',
            'offset': offset.toString(),
            'app_name': _appName,
          });

    final res = await _fetchData(uri);
    return res.map((data) {
      if (data is! List) return <SongEntity>[];
      final tracks = <SongEntity>[];
      for (final item in data.whereType<Map>()) {
        final mapped = _mapTrack(Map<String, dynamic>.from(item));
        if (mapped != null) {
          tracks.add(JamendoTrackModel.fromJson(mapped).toEntity());
        }
      }
      return tracks;
    });
  }

  Future<Either<String, Map<String, dynamic>>> catalog(
      Map<String, dynamic> body) async {
    final op = (body['operation'] ?? 'popular').toString();
    final query = (body['query'] ?? '').toString().trim();
    final genre = (body['genre'] ?? '').toString().trim();
    final rawId = decodeId((body['id'] ?? '').toString().trim());
    final limit = (body['limit'] as int?) ?? 20;
    final offset = (body['offset'] as int?) ?? 0;

    late final Uri uri;
    late final String kind; // 'track' | 'artist' | 'album'

    switch (op) {
      case 'popular':
      case 'new_releases':
        kind = 'track';
        uri = Uri.https('api.audius.co', '/v1/tracks/trending', {
          'limit': '$limit',
          'offset': '$offset',
          'time': op == 'new_releases' ? 'week' : 'month',
          'app_name': _appName,
        });
      case 'search':
        kind = 'track';
        uri = Uri.https(
            'api.audius.co',
            query.isEmpty ? '/v1/tracks/trending' : '/v1/tracks/search',
            {
              if (query.isNotEmpty) 'query': query,
              'limit': '$limit',
              'offset': '$offset',
              'app_name': _appName,
            });
      case 'genre':
        kind = 'track';
        uri = Uri.https('api.audius.co', '/v1/tracks/trending', {
          if (genre.isNotEmpty) 'genre': genre,
          'limit': '$limit',
          'offset': '$offset',
          'app_name': _appName,
        });
      case 'artists':
      case 'search_artists':
        kind = 'artist';
        uri = Uri.https('api.audius.co', '/v1/users/search', {
          'query': query.isEmpty ? 'pop' : query,
          'limit': '$limit',
          'offset': '$offset',
          'app_name': _appName,
        });
      case 'albums':
      case 'search_albums':
        kind = 'album';
        uri = Uri.https(
            'api.audius.co',
            query.isEmpty ? '/v1/playlists/trending' : '/v1/playlists/search',
            {
              if (query.isNotEmpty) 'query': query,
              if (query.isEmpty) 'type': 'album',
              'limit': '$limit',
              'offset': '$offset',
              'app_name': _appName,
            });
      case 'artist':
        kind = 'artist';
        uri = Uri.https(
            'api.audius.co', '/v1/users/$rawId', {'app_name': _appName});
      case 'album':
        kind = 'album';
        uri = Uri.https(
            'api.audius.co', '/v1/playlists/$rawId', {'app_name': _appName});
      case 'artist_tracks':
        kind = 'track';
        uri = Uri.https('api.audius.co', '/v1/users/$rawId/tracks', {
          'limit': '$limit',
          'offset': '$offset',
          'app_name': _appName,
        });
      case 'artist_albums':
        kind = 'album';
        uri = Uri.https('api.audius.co', '/v1/users/$rawId/albums', {
          'limit': '$limit',
          'offset': '$offset',
          'app_name': _appName,
        });
      case 'album_tracks':
        kind = 'track';
        uri = Uri.https('api.audius.co', '/v1/playlists/$rawId/tracks', {
          'app_name': _appName,
        });
      default:
        return const Left('Unsupported catalog operation.');
    }

    final res = await _fetchData(uri);
    return res.map((data) {
      final list = data is List
          ? data.whereType<Map>().toList()
          : (data is Map ? [data] : <Map>[]);
      final mapped = <Map<String, dynamic>>[];
      for (final item in list) {
        final row = Map<String, dynamic>.from(item);
        Map<String, dynamic>? out;
        if (kind == 'track') {
          out = _mapTrack(row);
        } else if (kind == 'artist') {
          out = _mapArtist(row);
        } else if (kind == 'album') {
          out = _mapAlbum(row);
        }
        if (out != null) mapped.add(out);
      }
      return <String, dynamic>{
        'headers': const {'status': 'success', 'code': 0},
        'results': mapped,
        'has_more': mapped.length >= limit,
      };
    });
  }

  Future<Either<String, dynamic>> _fetchData(Uri uri) async {
    try {
      final response = await _client.get(uri).timeout(timeout);
      if (response.statusCode != 200) {
        return const Left('Music service is temporarily unavailable.');
      }
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map || !decoded.containsKey('data')) {
        return const Left('Music service returned invalid data.');
      }
      return Right(decoded['data']);
    } on TimeoutException {
      return const Left('Music search timed out. Please retry.');
    } catch (_) {
      return const Left('Cannot reach music service. Check connection.');
    }
  }

  static String? _artwork(dynamic raw) {
    if (raw is! Map) return null;
    for (final k in const ['480x480', '1000x1000', '150x150']) {
      final url = raw[k];
      if (url is String && url.startsWith('https://')) return url;
    }
    return null;
  }

  static Map<String, dynamic>? _mapTrack(Map<String, dynamic> r) {
    final rawId = r['id']?.toString();
    final numId = encodeId(rawId);
    if (numId == null) return null;

    final user = r['user'] is Map
        ? Map<String, dynamic>.from(r['user'] as Map)
        : const <String, dynamic>{};
    final artistId = encodeId(user['id']?.toString());
    final image = _artwork(r['artwork']);
    final streamUrl =
        'https://api.audius.co/v1/tracks/$rawId/stream?app_name=$_appName';

    return <String, dynamic>{
      'id': numId,
      'name': (r['title'] as String?)?.trim().isNotEmpty == true
          ? r['title']
          : 'Untitled track',
      'artist_name': (user['name'] as String?)?.trim().isNotEmpty == true
          ? user['name']
          : 'Unknown artist',
      if (artistId != null) 'artist_id': artistId,
      'duration': (r['duration'] as num?) ?? 0,
      'releasedate': r['release_date'] ?? r['created_at'],
      'audio': streamUrl,
      if (image != null) 'image': image,
      if (image != null) 'album_image': image,
    };
  }

  static Map<String, dynamic>? _mapArtist(Map<String, dynamic> r) {
    final numId = encodeId(r['id']?.toString());
    if (numId == null) return null;
    final image = _artwork(r['profile_picture']);
    return <String, dynamic>{
      'id': numId,
      'name': (r['name'] as String?)?.trim().isNotEmpty == true
          ? r['name']
          : 'Unknown artist',
      if (image != null) 'image': image,
    };
  }

  static Map<String, dynamic>? _mapAlbum(Map<String, dynamic> r) {
    final numId = encodeId(r['id']?.toString());
    if (numId == null) return null;
    final user = r['user'] is Map
        ? Map<String, dynamic>.from(r['user'] as Map)
        : const <String, dynamic>{};
    final artistId = encodeId(user['id']?.toString());
    final image = _artwork(r['artwork']);
    return <String, dynamic>{
      'id': numId,
      'name': (r['playlist_name'] as String?)?.trim().isNotEmpty == true
          ? r['playlist_name']
          : 'Untitled album',
      if (artistId != null) 'artist_id': artistId,
      if (user['name'] != null) 'artist_name': user['name'],
      if (image != null) 'image': image,
      'releasedate': r['release_date'] ?? r['created_at'],
    };
  }
}
