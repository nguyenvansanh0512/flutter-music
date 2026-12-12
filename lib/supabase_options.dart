import 'dart:convert';
import 'package:flutter_dotenv/flutter_dotenv.dart';

class SupabaseConfig {
  static String get supabaseUrl => dotenv.env['SUPABASE_URL']?.trim() ?? '';
  static String get supabaseAnonKey =>
      dotenv.env['SUPABASE_ANON_KEY']?.trim() ?? '';

  static void validate() {
    final uri = Uri.tryParse(supabaseUrl);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw StateError('SUPABASE_URL must be a valid HTTPS project URL.');
    }
    final key = supabaseAnonKey;
    if (key.startsWith('sb_publishable_')) return;
    try {
      final payload = jsonDecode(utf8
              .decode(base64Url.decode(base64Url.normalize(key.split('.')[1]))))
          as Map<String, dynamic>;
      if (payload['role'] == 'anon') return;
    } catch (_) {
      // Never expose the supplied key in diagnostics.
    }
    throw StateError('Use only a Supabase publishable or anon key in Flutter.');
  }
}
