enum SongSource { supabase, jamendo }

class SongIdentity {
  final SongSource source;
  final String sourceId;
  SongIdentity(this.source, String id)
      : sourceId = source == SongSource.supabase ? id.toLowerCase() : id;
  factory SongIdentity.fromLegacy(String value) {
    if (value.startsWith('jamendo:')) {
      return SongIdentity(SongSource.jamendo, value.substring(8));
    }
    return SongIdentity(SongSource.supabase,
        value.startsWith('supabase:') ? value.substring(9) : value);
  }
  String get key => '${source.name}:$sourceId';
  bool get isValid => source == SongSource.jamendo
      ? RegExp(r'^[1-9][0-9]*$').hasMatch(sourceId)
      : RegExp(
              r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$')
          .hasMatch(sourceId);
  @override
  bool operator ==(Object other) => other is SongIdentity && other.key == key;
  @override
  int get hashCode => key.hashCode;
}
