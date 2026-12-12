import 'song_identity.dart';
export 'song_identity.dart';

class SongEntity {
  final SongSource source;
  final String? sourceUrl;
  final String? licenseUrl;
  bool get supportsFavorites => true;
  String get sourceId =>
      source == SongSource.jamendo && songId.startsWith('jamendo:')
          ? songId.substring(8)
          : songId;
  SongIdentity get identity => SongIdentity(source, sourceId);
  String get audioReference =>
      source == SongSource.jamendo ? identity.key : url;
  String? get lyricsReference => lyricsUrl;
  final String? album;
  final String? artistId, albumId;
  final int? trackNumber;
  final bool available;
  final String? unavailableReason;
  final String title;
  final String artist;
  final num duration;
  final DateTime releaseDate;
  final bool isFavorite;
  final String songId;
  final String url;
  final String? coverUrl;
  final String? genre;
  final String? lyricsUrl;

  SongEntity({
    this.source = SongSource.supabase,
    this.album,
    this.artistId,
    this.albumId,
    this.trackNumber,
    this.available = true,
    this.unavailableReason,
    this.sourceUrl,
    this.licenseUrl,
    required this.title,
    required this.artist,
    required this.duration,
    required this.releaseDate,
    required this.isFavorite,
    required this.songId,
    required this.url,
    this.coverUrl,
    this.genre,
    this.lyricsUrl,
  });
  SongEntity withFavorite(bool value) => SongEntity(
      title: title,
      artist: artist,
      duration: duration,
      releaseDate: releaseDate,
      isFavorite: value,
      songId: songId,
      url: url,
      coverUrl: coverUrl,
      genre: genre,
      lyricsUrl: lyricsUrl,
      source: source,
      sourceUrl: sourceUrl,
      licenseUrl: licenseUrl,
      album: album,
      artistId: artistId,
      albumId: albumId,
      trackNumber: trackNumber,
      available: available,
      unavailableReason: unavailableReason);
}
