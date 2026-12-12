import 'dart:convert';
import 'dart:typed_data';
import 'package:spotify/core/utils/lrc_parser.dart';

abstract final class AdminMedia {
  static String mime(String name) =>
      switch (name.split('.').last.toLowerCase()) {
        'mp3' => 'audio/mpeg',
        'wav' => 'audio/wav',
        'png' => 'image/png',
        'jpg' || 'jpeg' => 'image/jpeg',
        'webp' => 'image/webp',
        'lrc' => 'text/plain; charset=utf-8',
        _ => 'application/octet-stream'
      };
  static String? validate(String kind, String name, Uint8List bytes) {
    if (bytes.isEmpty) return 'The file is empty.';
    final ext = name.split('.').last.toLowerCase();
    final limit = kind == 'audio'
        ? 50 * 1024 * 1024
        : kind == 'cover'
            ? 5 * 1024 * 1024
            : 1024 * 1024;
    if (bytes.length > limit) {
      return 'File exceeds the app limit: ${limit ~/ 1024 ~/ 1024} MB. Bucket limits may be lower.';
    }
    bool starts(List<int> magic) =>
        bytes.length >= magic.length &&
        List.generate(magic.length, (i) => bytes[i] == magic[i])
            .every((v) => v);
    if (kind == 'audio') {
      final mp3 = starts([73, 68, 51]) ||
          (bytes.length >= 4 &&
              bytes[0] == 255 &&
              (bytes[1] & 224) == 224 &&
              (bytes[1] & 6) != 0);
      final wav = starts([82, 73, 70, 70]) &&
          bytes.length >= 12 &&
          ascii.decode(bytes.sublist(8, 12), allowInvalid: true) == 'WAVE';
      if (!(ext == 'mp3' && mp3 || ext == 'wav' && wav)) {
        return 'Choose an MP3 or WAV with matching file content.';
      }
    } else if (kind == 'cover') {
      final ok = (ext == 'png' && starts([137, 80, 78, 71, 13, 10, 26, 10])) ||
          (['jpg', 'jpeg'].contains(ext) && starts([255, 216, 255])) ||
          (ext == 'webp' &&
              starts([82, 73, 70, 70]) &&
              bytes.length >= 12 &&
              ascii.decode(bytes.sublist(8, 12), allowInvalid: true) == 'WEBP');
      if (!ok) {
        return 'Choose a PNG, JPEG or WebP image with matching file content.';
      }
    } else {
      try {
        final text = utf8.decode(bytes);
        if (ext != 'lrc' ||
            text.contains('\u0000') ||
            LrcParser.parse(text).where((l) => l.lyrics.isNotEmpty).isEmpty) {
          return 'Choose UTF-8 LRC with valid timestamps and lyrics.';
        }
      } on FormatException {
        return 'Lyrics must be UTF-8.';
      }
    }
    return null;
  }
}
