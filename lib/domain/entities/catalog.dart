import 'dart:convert';
import 'song_entity.dart';

enum CatalogKind { songs, artists, albums, genres }

class CatalogEntry {
  final String id, name;
  final SongSource source;
  final CatalogKind kind;
  final String? artistId, artistName, description, imageUrl;
  final DateTime? releaseDate;
  final int? songCount;
  const CatalogEntry(
      {required this.id,
      required this.name,
      required this.source,
      required this.kind,
      this.artistId,
      this.artistName,
      this.description,
      this.imageUrl,
      this.releaseDate,
      this.songCount});
  String get key => '${source.name}:${kind.name}:$id';
  static String? validId(SongSource source, dynamic value) {
    final id = value?.toString() ?? '';
    return (source == SongSource.jamendo
                ? RegExp(r'^[1-9][0-9]{0,19}$')
                : RegExp(
                    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'))
            .hasMatch(id)
        ? id
        : null;
  }

  static String? safeUrl(dynamic value) {
    final uri = Uri.tryParse(value is String ? value : '');
    return uri != null &&
            uri.scheme == 'https' &&
            uri.host.isNotEmpty &&
            uri.userInfo.isEmpty
        ? uri.toString()
        : null;
  }

  factory CatalogEntry.fromJson(
      Map<String, dynamic> row, SongSource source, CatalogKind kind) {
    final id = validId(source, row['id']);
    if (id == null) throw const FormatException('Invalid catalog ID');
    final raw = row[kind == CatalogKind.albums && source == SongSource.supabase
        ? 'title'
        : 'name'];
    final name = raw is String && raw.trim().isNotEmpty
        ? raw.trim()
        : 'Untitled ${kind.name}';
    return CatalogEntry(
        id: id,
        name: name,
        source: source,
        kind: kind,
        artistId: validId(source, row['artist_id']),
        artistName: row['artist_name'] as String?,
        description: (row[kind == CatalogKind.artists ? 'bio' : 'description']
            as String?),
        imageUrl: safeUrl(row['image_url'] ?? row['cover_url'] ?? row['image']),
        releaseDate: DateTime.tryParse(
            (row['release_date'] ?? row['releasedate'] ?? '').toString()),
        songCount: row['song_genres'] is List
            ? (row['song_genres'] as List).length
            : null);
  }
}

class CatalogPage {
  final List<SongEntity> songs;
  final List<CatalogEntry> entries;
  final bool hasMore;
  const CatalogPage(
      {this.songs = const [], this.entries = const [], this.hasMore = false});
  bool get isEmpty => songs.isEmpty && entries.isEmpty;
}

class CatalogQuery {
  final SongSource source;
  final CatalogKind kind;
  final String term, mode;
  final String? id, artistId, albumId, genreId;
  final int offset;
  const CatalogQuery(
      {this.source = SongSource.supabase,
      this.kind = CatalogKind.songs,
      this.term = '',
      this.mode = 'new_releases',
      this.id,
      this.artistId,
      this.albumId,
      this.genreId,
      this.offset = 0});
  CatalogQuery page(int offset) => CatalogQuery(
      source: source,
      kind: kind,
      term: term,
      mode: mode,
      id: id,
      artistId: artistId,
      albumId: albumId,
      genreId: genreId,
      offset: offset);
  String get key => jsonEncode([
        source.name,
        kind.name,
        term,
        mode,
        id,
        artistId,
        albumId,
        genreId,
        offset
      ]);
}

class SongCatalogSelection {
  final CatalogEntry? artist, album;
  final List<CatalogEntry> genres;
  final String? albumText, error;
  final int? trackNumber;
  final bool edited;
  const SongCatalogSelection(
      {this.artist,
      this.album,
      this.genres = const [],
      this.albumText,
      this.error,
      this.trackNumber,
      this.edited = false});
  Map<String, dynamic> get fields => {
        'artist_id': artist?.id,
        'album_id': album?.id,
        'track_number': trackNumber,
        'album': albumText
      };
}
