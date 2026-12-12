import 'package:spotify/domain/entities/song_entity.dart';

class SongModel {
  String? artistId, albumId;
  int? trackNumber;
  String? title, artist, songId, url, coverUrl, genre, lyricsUrl, album;
  num? duration;
  DateTime? releaseDate;
  bool? isFavorite;
  SongModel(
      {required this.title,
      required this.artist,
      required this.duration,
      required this.releaseDate,
      required this.isFavorite,
      required this.songId,
      this.url,
      this.coverUrl,
      this.genre,
      this.lyricsUrl,
      this.album});
  SongModel.fromJson(Map<String, dynamic> data) {
    title = data['title'] as String?;
    artist = data['artist'] as String?;
    duration = num.tryParse(data['duration']?.toString() ?? '');
    songId = data['id']?.toString();
    url = data['url'] as String?;
    coverUrl = data['coverUrl'] as String?;
    genre = data['genre'] as String?;
    lyricsUrl = data['lyricsUrl'] as String?;
    album = data['album'] as String?;
    artistId = data['artist_id'] as String?;
    albumId = data['album_id'] as String?;
    trackNumber = int.tryParse(data['track_number']?.toString() ?? '');
    isFavorite = false;
    releaseDate = DateTime.tryParse(data['releaseDate']?.toString() ?? '');
  }
}

extension SongModelX on SongModel {
  SongEntity toEntity() => SongEntity(
        title: title?.trim().isNotEmpty == true ? title! : 'Untitled track',
        artist: artist?.trim().isNotEmpty == true ? artist! : 'Unknown artist',
        duration: duration != null && duration!.isFinite && duration! >= 0
            ? duration!
            : 0,
        releaseDate: releaseDate ?? DateTime.utc(1970),
        isFavorite: isFavorite ?? false,
        songId: songId ?? '',
        url: url ?? '',
        coverUrl: coverUrl,
        genre: genre,
        lyricsUrl: lyricsUrl,
        album: album,
        artistId: artistId,
        albumId: albumId,
        trackNumber: trackNumber,
        available: url?.isNotEmpty == true,
      );
}
