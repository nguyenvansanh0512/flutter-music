import 'package:spotify/domain/entities/song_entity.dart';

class JamendoTrackModel {
  final Map<String, dynamic> data;
  JamendoTrackModel.fromJson(this.data);

  static String _text(dynamic value) => value is String ? value.trim() : '';
  static String? _url(dynamic value) {
    final uri = Uri.tryParse(_text(value));
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return null;
    }
    return uri.toString();
  }

  SongEntity toEntity() {
    final id = data['id']?.toString() ?? '';
    if (!RegExp(r'^\d+$').hasMatch(id)) {
      throw const FormatException('Invalid Jamendo track ID.');
    }
    final title = _text(data['name']);
    final artist = _text(data['artist_name']);
    final duration = num.tryParse(data['duration']?.toString() ?? '');
    final license = Uri.tryParse(_text(data['license_ccurl']));
    // Some API license links use HTTP. Upgrade known Creative Commons links.
    final licenseUrl = license != null &&
            license.host == 'creativecommons.org' &&
            (license.scheme == 'http' || license.scheme == 'https')
        ? license.replace(scheme: 'https', query: '', fragment: '').toString()
        : null;
    return SongEntity(
      title: title.isEmpty ? 'Untitled track' : title,
      artist: artist.isEmpty ? 'Unknown artist' : artist,
      duration:
          duration != null && duration.isFinite && duration >= 0 ? duration : 0,
      releaseDate:
          DateTime.tryParse(_text(data['releasedate'])) ?? DateTime.utc(1970),
      isFavorite: false,
      songId: 'jamendo:$id',
      // Never fall back to audiodownload: only the stream may be used for playback.
      url: _url(data['audio']) ?? '',
      available: _url(data['audio']) != null,
      coverUrl: _url(data['image']) ?? _url(data['album_image']),
      source: SongSource.jamendo,
      album:
          _text(data['album_name']).isEmpty ? null : _text(data['album_name']),
      artistId: _id(data['artist_id']),
      albumId: _id(data['album_id']),
      trackNumber: (int.tryParse(data['position']?.toString() ?? '') ?? 0) > 0
          ? int.parse(data['position'].toString())
          : null,
      sourceUrl: 'https://www.jamendo.com/track/$id',
      licenseUrl: licenseUrl,
    );
  }

  static String? _id(dynamic value) =>
      RegExp(r'^[1-9][0-9]{0,19}$').hasMatch(value?.toString() ?? '')
          ? value.toString()
          : null;
}
