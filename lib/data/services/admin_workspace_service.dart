import 'package:supabase_flutter/supabase_flutter.dart';

abstract class AdminWorkspaceService {
  String? get owner;
  Stream<String?> get changes;
  Future<bool> authorized();
  Future<Map<String, dynamic>> overview();
  Future<Map<String, dynamic>> songs(
      {String term = '',
      int offset = 0,
      String sort = 'newest',
      String? artist,
      String? album,
      String? genre});
  Future<List<Map<String, dynamic>>> media(
      String bucket, String folder, int offset);
  Future<void> deleteCatalog(String table, String id);
  Future<void> logout();
}

class AdminWorkspaceServiceImpl implements AdminWorkspaceService {
  final SupabaseClient client;
  AdminWorkspaceServiceImpl(this.client);
  @override
  String? get owner => client.auth.currentUser?.id;
  @override
  Stream<String?> get changes =>
      client.auth.onAuthStateChange.map((s) => s.session?.user.id);
  @override
  Future<bool> authorized() async =>
      owner != null &&
      await client.rpc('is_admin').timeout(const Duration(seconds: 15)) == true;
  Future<Map<String, dynamic>> _rpc(
      String name, Map<String, dynamic> params) async {
    final user = owner;
    if (user == null) throw StateError('Admin permission required.');
    try {
      final data = await client
          .rpc(name, params: params)
          .timeout(const Duration(seconds: 15));
      if (owner != user) throw StateError('Session changed. Reopen Admin.');
      return Map<String, dynamic>.from(data as Map);
    } on PostgrestException catch (e) {
      throw StateError(['PGRST202', '42P01', '42703', 'PGRST205']
              .contains(e.code)
          ? 'Admin tools require migration 010 and VERIFY_010.sql. Existing upload remains available.'
          : 'Admin request denied or database unavailable. Refresh and check permissions.');
    }
  }

  @override
  Future<Map<String, dynamic>> overview() => _rpc('admin_catalog_overview', {});
  @override
  Future<Map<String, dynamic>> songs(
          {String term = '',
          int offset = 0,
          String sort = 'newest',
          String? artist,
          String? album,
          String? genre}) =>
      _rpc('admin_song_page', {
        'p_term': term,
        'p_offset': offset,
        'p_sort': sort,
        'p_artist': artist,
        'p_album': album,
        'p_genre': genre
      });
  @override
  Future<List<Map<String, dynamic>>> media(
      String bucket, String folder, int offset) async {
    if (!await authorized() ||
        !['songs', 'song-covers', 'lyrics'].contains(bucket)) {
      throw StateError('Admin permission required.');
    }
    final user = owner;
    final files = await client.storage
        .from(bucket)
        .list(
            path: folder,
            searchOptions: SearchOptions(limit: 26, offset: offset))
        .timeout(const Duration(seconds: 15));
    if (owner != user) throw StateError('Session changed.');
    return files
        .map((f) => {'name': f.name, 'id': f.id, 'metadata': f.metadata})
        .toList();
  }

  @override
  Future<void> deleteCatalog(String table, String id) async {
    if (!['artists', 'albums', 'genres'].contains(table) ||
        !await authorized()) {
      throw StateError('Admin permission required.');
    }
    await client.from(table).delete().eq('id', id).select('id').single();
  }

  @override
  Future<void> logout() => client.auth.signOut();
}
