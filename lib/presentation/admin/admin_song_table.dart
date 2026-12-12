import 'package:flutter/material.dart';
import 'package:spotify/data/models/song_model.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:spotify/shared/widgets/music_ui.dart';

class AdminSongTable extends StatelessWidget {
  final List<Map<String, dynamic>> rows;
  final void Function(String, SongEntity) action;
  final bool busy;
  const AdminSongTable(
      {super.key, required this.rows, required this.action, this.busy = false});
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
          dataRowMaxHeight: 72,
          columns: const [
            DataColumn(label: Text('Artwork')),
            DataColumn(label: Text('Song / artist')),
            DataColumn(label: Text('Album')),
            DataColumn(label: Text('Genres')),
            DataColumn(label: Text('Duration')),
            DataColumn(label: Text('Release')),
            DataColumn(label: Text('Media')),
            DataColumn(label: Text('Actions'))
          ],
          rows: rows.map((row) {
            final song = SongModel.fromJson(row).toEntity();
            Widget label(String value) => SizedBox(
                width: 130,
                child:
                    Text(value, maxLines: 2, overflow: TextOverflow.ellipsis));
            return DataRow(cells: [
              DataCell(
                  MusicArtwork(url: song.coverUrl, seed: song.title, size: 40)),
              DataCell(SizedBox(
                  width: 200,
                  child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(song.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                const TextStyle(fontWeight: FontWeight.bold)),
                        Text(song.artist,
                            maxLines: 1, overflow: TextOverflow.ellipsis)
                      ]))),
              DataCell(label(song.album ?? '—')),
              DataCell(label((row['genres'] as List? ?? []).join(', '))),
              DataCell(Text(
                  '${song.duration.toInt() ~/ 60}:${(song.duration.toInt() % 60).toString().padLeft(2, '0')}')),
              DataCell(
                  Text(song.releaseDate.toIso8601String().substring(0, 10))),
              DataCell(label(
                  '${song.coverUrl?.isNotEmpty == true ? 'Cover' : 'No cover'} · ${song.lyricsUrl?.isNotEmpty == true ? 'Lyrics' : 'No lyrics'}')),
              DataCell(PopupMenuButton<String>(
                  enabled: !busy,
                  tooltip: 'Song actions',
                  onSelected: (v) => action(v, song),
                  itemBuilder: (_) => const [
                        PopupMenuItem(value: 'preview', child: Text('Preview')),
                        PopupMenuItem(value: 'edit', child: Text('Edit')),
                        PopupMenuItem(value: 'delete', child: Text('Delete'))
                      ]))
            ]);
          }).toList()));
}
