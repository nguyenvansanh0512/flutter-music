import 'package:flutter/material.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:url_launcher/link.dart';

class SongAttribution extends StatelessWidget {
  final SongEntity song;
  final bool compact;
  const SongAttribution({required this.song, super.key, this.compact = false});

  Widget _link(String label, String url) => Link(
        uri: Uri.parse(url),
        target: LinkTarget.blank,
        builder: (context, followLink) => TextButton(
            style: compact
                ? TextButton.styleFrom(
                    minimumSize: const Size(40, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    textStyle: const TextStyle(fontSize: 10))
                : null,
            onPressed: followLink,
            child: Text(label)),
      );

  @override
  Widget build(BuildContext context) {
    if (song.source != SongSource.jamendo) return const SizedBox.shrink();
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (!compact) const Text('Music provided by Jamendo'),
        if (song.sourceUrl != null || song.identity.isValid)
          _link(
              compact ? 'Jamendo ↗' : 'Original track',
              song.sourceUrl ??
                  'https://www.jamendo.com/track/${song.sourceId}'),
        if (song.licenseUrl != null)
          _link(
              compact
                  ? 'License ↗'
                  : 'License: ${Uri.parse(song.licenseUrl!).pathSegments.where((s) => s.isNotEmpty).skip(1).join('/').toUpperCase()}',
              song.licenseUrl!)
        else
          Text(
              compact
                  ? 'License: original page'
                  : 'License: see original track',
              style: compact ? const TextStyle(fontSize: 10) : null),
      ],
    );
  }
}
