import 'package:dartz/dartz.dart';
import '../entities/song_entity.dart';

const historyUnavailable =
    'Listening history is not ready. Ask the owner to apply migration 009 and VERIFY_009.sql.';

class ListeningCheckpoint {
  final String id, owner;
  final SongEntity song;
  final DateTime started;
  final int milliseconds, durationMs;
  final bool ended;
  const ListeningCheckpoint(this.id, this.owner, this.song, this.started,
      this.milliseconds, this.durationMs,
      {this.ended = false});
  bool get qualified =>
      durationMs > 0 &&
      milliseconds >= (durationMs >= 30000 ? 30000 : (durationMs * .8).ceil());
}

class ListeningEntry {
  final String id;
  final SongEntity song;
  final DateTime started, last;
  final int milliseconds;
  final bool qualified;
  const ListeningEntry(
      {required this.id,
      required this.song,
      required this.started,
      required this.last,
      required this.milliseconds,
      required this.qualified});
}

class ListeningPage {
  final List<ListeningEntry> entries;
  final bool hasMore;
  final String? warning;
  const ListeningPage(this.entries, {this.hasMore = false, this.warning});
}

class ListeningStats {
  final int milliseconds, sessions, qualified, unique;
  final List<Map<String, dynamic>> songs, artists, days, genres;
  const ListeningStats(
      {this.milliseconds = 0,
      this.sessions = 0,
      this.qualified = 0,
      this.unique = 0,
      this.songs = const [],
      this.artists = const [],
      this.days = const [],
      this.genres = const []});
  factory ListeningStats.fromJson(Map<String, dynamic> j) => ListeningStats(
      milliseconds: (j['listened_ms'] as num).toInt(),
      sessions: (j['sessions'] as num).toInt(),
      qualified: (j['qualified_plays'] as num).toInt(),
      unique: (j['unique_tracks'] as num).toInt(),
      songs: List<Map<String, dynamic>>.from(j['songs']),
      artists: List<Map<String, dynamic>>.from(j['artists']),
      days: List<Map<String, dynamic>>.from(j['days']),
      genres: List<Map<String, dynamic>>.from(j['genres']));
}

abstract class ListeningRepository {
  void retryAvailability() {}
  String? get userId;
  Stream<String?> get userChanges;
  Future<Either<String, bool>> checkpoint(ListeningCheckpoint value);
  Future<Either<String, ListeningPage>> history(
      {int offset = 0, bool recent = false});
  Future<Either<String, ListeningStats>> stats(int days);
  Future<Either<String, List<Map<String, dynamic>>>> charts(String period,
      {bool local = false});
  Future<Either<String, List<SongEntity>>> resolve(
      List<SongIdentity> identities);
  Future<Either<String, bool>> delete({String? id, bool all = false});
}

// Only already-loaded candidates; no history profile is sent upstream.
List<SongEntity> personalize(List<SongEntity> candidates,
    List<ListeningEntry> recent, Set<String> favorites) {
  final artists = recent
      .map((r) => '${r.song.source.name}:${r.song.artistId}')
      .where((s) => !s.endsWith(':null'))
      .toSet();
  int score(SongEntity song) =>
      (favorites.contains(song.identity.key) ? 6 : 0) +
      (artists.contains('${song.source.name}:${song.artistId}') ? 4 : 0) -
      recent.where((e) => e.song.identity == song.identity).length * 3;
  final unique =
      {for (final song in candidates) song.identity.key: song}.values.toList();
  final order = {
    for (var i = 0; i < unique.length; i++) unique[i].identity.key: i
  };
  unique.sort((a, b) {
    final n = score(b).compareTo(score(a));
    return n == 0
        ? order[a.identity.key]!.compareTo(order[b.identity.key]!)
        : n;
  });
  return unique.take(4).toList();
}
