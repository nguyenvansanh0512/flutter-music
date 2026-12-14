import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:dartz/dartz.dart';
import 'package:http/http.dart' as http;
import 'package:spotify/core/config/jamendo_config.dart';
import 'package:spotify/data/models/jamendo_track_model.dart';
import 'package:spotify/data/services/audius_catalog_fallback.dart';
import 'package:spotify/domain/entities/song_entity.dart';

class JamendoApiService {
  final http.Client _client;
  final String _clientId;
  final Duration timeout;
  final bool _direct;
  final Future<FunctionResponse> Function(Map<String, dynamic>)? _invoke;
  final String? Function()? _sessionScope;
  late final AudiusCatalogFallback _itunes =
      AudiusCatalogFallback(client: _client, timeout: timeout);
  bool _edgeUnavailable = false;
  final _pending = <String, Future<Either<String, List<SongEntity>>>>{};
  final _catalogPending =
      <String, Future<Either<String, Map<String, dynamic>>>>{};
  DateTime? _retryAt;
  String? _blockedScope;
  JamendoApiService(
      {http.Client? client,
      String? clientId,
      bool? devDirect,
      Future<FunctionResponse> Function(Map<String, dynamic>)? invoke,
      String? Function()? sessionScope,
      this.timeout = const Duration(seconds: 15)})
      : _client = client ?? http.Client(),
        _clientId = kReleaseMode ? '' : (clientId ?? JamendoConfig.clientId),
        _direct = !kReleaseMode &&
            (devDirect ?? (clientId != null || JamendoConfig.devDirect)),
        _invoke = invoke,
        _sessionScope = sessionScope;

  Future<Either<String, List<SongEntity>>> _directTracks(
      {String query = '', List<String>? ids, int offset = 0}) async {
    if (ids != null && ids.isEmpty) return const Right([]);
    if (_clientId.trim().isEmpty) {
      return const Left('Jamendo local configuration is missing.');
    }
    if (ids != null &&
        (ids.length > 50 ||
            ids.any((id) => !RegExp(r'^[1-9][0-9]*$').hasMatch(id)))) {
      return const Left('Invalid Jamendo references.');
    }
    final search = query.trim();
    final uri = Uri.https('api.jamendo.com', '/v3.0/tracks/', {
      'client_id': _clientId,
      'format': 'json',
      'limit': ids == null ? '20' : ids.length.toString(),
      'offset': offset.toString(),
      if (ids != null) 'id': ids.join(' '),
      if (ids != null) 'type': 'single albumtrack',
      'order': search.isEmpty ? 'popularity_total' : 'relevance',
      'audioformat': 'mp32',
      'imagesize': '500',
      if (search.isNotEmpty) 'search': search,
    });
    try {
      final response = await _client.get(uri).timeout(timeout);
      if (response.statusCode == 429) {
        return const Left(
            'Jamendo rate limit reached. Please wait before retrying.');
      }
      if (response.statusCode != 200) {
        return const Left('Jamendo is unavailable. Please try again later.');
      }
      final document = jsonDecode(utf8.decode(response.bodyBytes));
      if (document is! Map<String, dynamic> || document['headers'] is! Map) {
        return const Left('Jamendo returned an invalid response.');
      }
      final headers = document['headers'] as Map;
      if (headers['status'] != 'success' || headers['code'].toString() != '0') {
        return const Left(
            'Jamendo rejected the request. Check local configuration or try later.');
      }
      final results = document['results'];
      if (results is! List) {
        return const Left('Jamendo returned an invalid track list.');
      }
      final tracks = <SongEntity>[];
      for (final item in results) {
        if (item is! Map<String, dynamic>) {
          return const Left('Jamendo returned an invalid track.');
        }
        tracks.add(JamendoTrackModel.fromJson(item).toEntity());
      }
      return Right(tracks);
    } on TimeoutException {
      return const Left('Jamendo timed out. Please retry.');
    } on FormatException {
      return const Left('Jamendo returned invalid track data.');
    } catch (_) {
      return const Left(
          'Cannot reach Jamendo. Check your network; browser CORS may also block access.');
    }
  }

  Future<Either<String, List<SongEntity>>> getTracks(
      {String query = '', List<String>? ids, int offset = 0}) {
    final search = query.trim();
    if (ids != null && ids.isEmpty) return Future.value(const Right([]));
    if (search.length > 120 ||
        RegExp(r'[\x00-\x1f]').hasMatch(search) ||
        offset < 0 ||
        offset > 1000 ||
        (ids != null &&
            (ids.length > 50 ||
                ids.any(
                    (id) => !RegExp(r'^[1-9][0-9]{0,19}$').hasMatch(id))))) {
      return Future.value(const Left('Invalid Jamendo request.'));
    }
    String scope = 'dev-direct';
    if (!_direct) {
      try {
        scope = (_sessionScope ??
                () => Supabase
                    .instance.client.auth.currentSession?.accessToken)() ??
            '';
      } catch (_) {
        scope = '';
      }
      if (scope.isEmpty) {
        return Future.value(const Left('Sign in again to load Jamendo music.'));
      }
    }
    if (_blockedScope == scope &&
        _retryAt != null &&
        DateTime.now().isBefore(_retryAt!)) {
      final wait = _retryAt!.difference(DateTime.now()).inSeconds + 1;
      return Future.value(
          Left('Jamendo rate limit reached. Retry after $wait seconds.'));
    }
    final sortedIds = ids == null ? null : (ids.toSet().toList()..sort());
    final body = <String, dynamic>{
      'operation': sortedIds == null
          ? (search.isEmpty ? 'popular' : 'search')
          : (sortedIds.length == 1 ? 'track' : 'batch'),
      if (sortedIds == null) ...{'limit': 20, 'offset': offset},
      if (search.isNotEmpty && sortedIds == null) 'query': search,
      if (sortedIds?.length == 1) 'id': sortedIds!.single,
      if (sortedIds != null && sortedIds.length > 1) 'ids': sortedIds,
    };
    final key = '$scope:${jsonEncode(body)}';
    return _pending[key] ??= (_direct
            ? _directTracks(query: search, ids: sortedIds, offset: offset)
            : (_edgeUnavailable && _invoke == null
                ? _itunes.getTracks(
                    query: search, ids: sortedIds, offset: offset)
                : _edge(body, scope).then((res) async {
                    if (_edgeUnavailable && _invoke == null) {
                      return _itunes.getTracks(
                          query: search, ids: sortedIds, offset: offset);
                    }
                    return res;
                  })))
        .whenComplete(() {
      _pending.remove(key);
    });
  }

  Future<Either<String, List<SongEntity>>> _edge(
      Map<String, dynamic> body, String scope) async {
    try {
      final response = await (_invoke ??
              (body) => Supabase.instance.client.functions
                  .invoke('music-catalog', body: body))(body)
          .timeout(timeout);
      if (response.status != 200) {
        return Left(_edgeError(response.status, response.data, scope));
      }
      final doc = response.data;
      if (doc is! Map ||
          doc['headers'] is! Map ||
          doc['headers']['status'] != 'success' ||
          doc['headers']['code'].toString() != '0' ||
          doc['results'] is! List) {
        return const Left('Music catalog returned invalid data.');
      }
      final results = doc['results'] as List;
      if (results.length > 50) {
        return const Left('Music catalog returned invalid data.');
      }
      return Right(results
          .map((row) =>
              JamendoTrackModel.fromJson(Map<String, dynamic>.from(row as Map))
                  .toEntity())
          .toList());
    } on FunctionException catch (e) {
      return Left(_edgeError(e.status, e.details, scope));
    } on TimeoutException {
      return const Left('Music catalog timed out. Please retry.');
    } catch (_) {
      _edgeUnavailable = true;
      return const Left(
          'Cannot reach music catalog. Check connection or Edge deployment.');
    }
  }

  String _edgeError(int status, dynamic details, String scope) {
    final error = details is Map && details['error'] is Map
        ? details['error'] as Map
        : const {};
    if (status == 401 || status == 403) {
      return 'Session expired or access denied. Sign in again.';
    }
    if (status == 404) {
      _edgeUnavailable = true;
      return 'Music catalog Edge Function is not deployed.';
    }
    if (status == 429) {
      final seconds =
          (int.tryParse(error['retry_after'].toString()) ?? 60).clamp(1, 3600);
      _retryAt = DateTime.now().add(Duration(seconds: seconds));
      _blockedScope = scope;
      return 'Jamendo rate limit reached. Retry after $seconds seconds.';
    }
    if (error['code'] == 'JAMENDO_NOT_CONFIGURED') {
      _edgeUnavailable = true;
      return 'Music catalog JAMENDO_CLIENT_ID secret is not configured.';
    }
    if (error['code'] == 'QUOTA_UNAVAILABLE') {
      return 'Music catalog quota is unavailable. Check migration 004.';
    }
    if (status == 400) {
      return 'Invalid music catalog request.';
    }
    if (status == 504) {
      return 'Music catalog timed out. Please retry.';
    }
    return 'Music catalog is unavailable. Please retry later.';
  }

  Future<Either<String, List<SongEntity>>> getByIds(List<String> ids) =>
      getTracks(ids: ids);
  // Extended catalog always uses Edge, including debug builds. No direct fallback.
  Future<Either<String, Map<String, dynamic>>> catalog(
      Map<String, dynamic> body) {
    String scope;
    try {
      scope = (_sessionScope ??
              () => Supabase
                  .instance.client.auth.currentSession?.accessToken)() ??
          '';
    } catch (_) {
      scope = '';
    }
    if (scope.isEmpty) {
      return Future.value(const Left('Sign in again to load music catalog.'));
    }
    if (_blockedScope == scope &&
        _retryAt != null &&
        DateTime.now().isBefore(_retryAt!)) {
      return Future.value(Left(
          'Jamendo rate limit reached. Retry after ${_retryAt!.difference(DateTime.now()).inSeconds + 1} seconds.'));
    }
    final key = '$scope:${jsonEncode(body)}';
    return _catalogPending[key] ??= (_edgeUnavailable && _invoke == null
            ? _itunes.catalog(body)
            : _catalogRequest(body, scope).then((res) async {
                if (_edgeUnavailable && _invoke == null) {
                  return _itunes.catalog(body);
                }
                return res;
              }))
        .whenComplete(() {
      _catalogPending.remove(key);
    });
  }

  Future<Either<String, Map<String, dynamic>>> _catalogRequest(
      Map<String, dynamic> body, String scope) async {
    try {
      final response = await (_invoke ??
              (body) => Supabase.instance.client.functions
                  .invoke('music-catalog', body: body))(body)
          .timeout(timeout);
      if (response.status != 200) {
        return Left(response.status == 400
            ? 'Extended music catalog is unavailable. Ask the owner to redeploy music-catalog for Prompt 07.'
            : _edgeError(response.status, response.data, scope));
      }
      final data = response.data;
      if (data is! Map ||
          data['headers'] is! Map ||
          data['headers']['status'] != 'success' ||
          data['headers']['code'].toString() != '0' ||
          data['results'] is! List ||
          (data['results'] as List).length > 50) {
        return const Left('Music catalog returned invalid data.');
      }
      return Right(Map<String, dynamic>.from(data));
    } on FunctionException catch (e) {
      return Left(e.status == 400
          ? 'Extended music catalog requires music-catalog redeployment (Prompt 07).'
          : _edgeError(e.status, e.details, scope));
    } on TimeoutException {
      return const Left('Music catalog timed out. Retry later.');
    } catch (_) {
      _edgeUnavailable = true;
      return const Left(
          'Cannot reach music catalog. Check connection or deployment.');
    }
  }

  void close() => _client.close();
}
