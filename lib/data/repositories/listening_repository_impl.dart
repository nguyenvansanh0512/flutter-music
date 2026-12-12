import 'package:dartz/dartz.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:spotify/domain/listening/listening.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import '../models/song_model.dart';
import '../services/jamendo_api_service.dart';

class ListeningRepositoryImpl extends ListeningRepository {
  final SupabaseClient client;
  final JamendoApiService jamendo;
  bool _missing = false;
  ListeningRepositoryImpl(this.client, this.jamendo);
  @override
  String? get userId => client.auth.currentUser?.id;
  @override
  Stream<String?> get userChanges =>
      client.auth.onAuthStateChange.map((e) => e.session?.user.id).distinct();
  @override
  void retryAvailability() {
    _missing = false;
  }

  Future<Either<String, T>> _call<T>(Future<T> Function(String) run) async {
    final owner = userId;
    if (owner == null) {
      return const Left('Sign in to view your listening activity.');
    }
    if (_missing) return const Left(historyUnavailable);
    try {
      final value = await run(owner).timeout(const Duration(seconds: 12));
      if (owner != userId) {
        return const Left('Session changed. Refresh this page.');
      }
      return Right(value);
    } catch (e) {
      if (e is PostgrestException &&
          ['42P01', '42703', 'PGRST202', 'PGRST205', 'PGRST200']
              .contains(e.code)) {
        _missing = true;
        return const Left(historyUnavailable);
      }
      return const Left(
          'Could not load/save listening activity. Check connection and retry.');
    }
  }

  @override
  Future<Either<String, bool>> checkpoint(ListeningCheckpoint v) =>
      _call((u) async {
        if (u != v.owner) throw StateError('Session changed');
        return await client.rpc('history_checkpoint', params: {
          'p_session': v.id,
          'p_source': v.song.source.name,
          'p_source_id': v.song.identity.sourceId,
          'p_started': v.started.toUtc().toIso8601String(),
          'p_listened_ms': v.milliseconds,
          'p_duration_ms': v.durationMs,
          'p_artist_id': v.song.artistId,
          'p_ended': v.ended,
          'p_expected_owner': v.owner
        }) as bool;
      });
  SongEntity _placeholder(SongIdentity id) => SongEntity(
      title:
          '${id.source == SongSource.jamendo ? 'Jamendo' : 'Local'} track ${id.sourceId}',
      artist: 'Metadata unavailable',
      duration: 0,
      releaseDate: DateTime.utc(1970),
      isFavorite: false,
      songId: id.source == SongSource.jamendo
          ? 'jamendo:${id.sourceId}'
          : id.sourceId,
      url: '',
      source: id.source,
      available: false,
      unavailableReason: 'Track unavailable. Listening totals are preserved.',
      sourceUrl: id.source == SongSource.jamendo
          ? 'https://www.jamendo.com/track/${id.sourceId}'
          : null);
  SongIdentity _identity(Map<String, dynamic> r) => SongIdentity(
      SongSource.values.byName(r['source'] as String),
      r['source_id'] as String);
  Future<(Map<String, SongEntity>, String?)> _metadata(
      List<SongIdentity> ids) async {
    final result = <String, SongEntity>{};
    String? warning;
    final local = ids
        .where((i) => i.source == SongSource.supabase)
        .map((i) => i.sourceId)
        .toSet()
        .toList();
    if (local.isNotEmpty) {
      final rows = await client.from('Songs').select().inFilter('id', local);
      for (final row in rows) {
        final s = SongModel.fromJson(row).toEntity();
        result[s.identity.key] = s;
      }
    }
    final remote = ids
        .where((i) => i.source == SongSource.jamendo)
        .map((i) => i.sourceId)
        .toSet()
        .toList();
    if (remote.isNotEmpty) {
      final fetched = await jamendo.getByIds(remote);
      fetched.fold((e) => warning = e, (songs) {
        for (final s in songs) {
          result[s.identity.key] = s;
        }
      });
    }
    return (result, warning);
  }

  @override
  Future<Either<String, List<SongEntity>>> resolve(List<SongIdentity> ids) =>
      _call((u) async {
        if (ids.length > 50 || ids.any((i) => !i.isValid)) {
          throw const FormatException();
        }
        final (songs, _) = await _metadata(ids);
        return ids.map((i) => songs[i.key] ?? _placeholder(i)).toList();
      });
  @override
  Future<Either<String, ListeningPage>> history(
          {int offset = 0, bool recent = false}) =>
      _call((u) async {
        if (offset < 0) throw const FormatException();
        final List<dynamic> rows = recent
            ? await client.rpc('history_recent')
            : await client
                .from('listening_history')
                .select()
                .eq('user_id', u)
                .order('last_listened_at', ascending: false)
                .order('id', ascending: false)
                .range(offset, offset + 50);
        final page = rows
            .take(50)
            .map((r) => Map<String, dynamic>.from(r as Map))
            .toList();
        final ids = page.map(_identity).toList();
        final (songs, warning) = await _metadata(ids);
        return ListeningPage(
            page.map((r) {
              final id = _identity(r);
              return ListeningEntry(
                  id: r['id'] as String,
                  song: songs[id.key] ?? _placeholder(id),
                  started: DateTime.parse(r['started_at'] as String),
                  last: DateTime.parse(r['last_listened_at'] as String),
                  milliseconds: (r['listened_ms'] as num).toInt(),
                  qualified: r['qualified_play'] as bool);
            }).toList(),
            hasMore: !recent && rows.length > 50,
            warning: warning);
      });
  @override
  Future<Either<String, ListeningStats>> stats(int days) =>
      _call((u) async => ListeningStats.fromJson(Map<String, dynamic>.from(
          await client.rpc('history_stats', params: {'p_days': days}) as Map)));
  @override
  Future<Either<String, List<Map<String, dynamic>>>> charts(String period,
          {bool local = false}) =>
      _call((u) async => List<Map<String, dynamic>>.from(await client.rpc(
          'history_charts',
          params: {'p_period': period, 'p_local': local}) as List));
  @override
  Future<Either<String, bool>> delete({String? id, bool all = false}) =>
      _call((u) async {
        await client.rpc('history_delete',
            params: {'p_id': id, 'p_all': all, 'p_expected_owner': u});
        return true;
      });
}
