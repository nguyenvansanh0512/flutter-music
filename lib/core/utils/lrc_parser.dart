class LrcLine {
  final Duration timestamp;
  final String lyrics;
  LrcLine({required this.timestamp, required this.lyrics});
}

class LrcParser {
  static List<LrcLine> parse(String lrcContent) {
    final result = <LrcLine>[];
    final stamp = RegExp(r'\[(\d+):(\d{2})(?:\.(\d{1,3}))?\]');
    for (final line in lrcContent.split('\n')) {
      final matches = stamp.allMatches(line).toList();
      if (matches.isEmpty) continue;
      final lyrics = line.substring(matches.last.end).trim();
      for (final match in matches) {
        final seconds = int.parse(match.group(2)!);
        if (seconds >= 60) continue;
        result.add(LrcLine(
          timestamp: Duration(
            minutes: int.parse(match.group(1)!),
            seconds: seconds,
            milliseconds: int.parse((match.group(3) ?? '0').padRight(3, '0')),
          ),
          lyrics: lyrics,
        ));
      }
    }
    result.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    return result;
  }

  static int findCurrentLineIndex(
      List<LrcLine> lines, Duration currentPosition) {
    for (int i = lines.length - 1; i >= 0; i--) {
      if (currentPosition >= lines[i].timestamp) return i;
    }
    return -1;
  }
}
