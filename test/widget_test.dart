import 'dart:convert';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:spotify/core/utils/lrc_parser.dart';
import 'package:spotify/data/models/create_user_req.dart';
import 'package:spotify/data/services/auth_supabase_service.dart';
import 'package:spotify/data/services/admin_supabase_service.dart';
import 'package:spotify/data/services/song_supabase_service.dart';
import 'package:spotify/supabase_options.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

String jwt(String role) => 'header.${base64Url.encode(utf8.encode(jsonEncode({
          'role': role
        })))}.signature';

class MemoryAuthStorage extends GotrueAsyncStorage {
  final values = <String, String>{};
  @override
  Future<String?> getItem({required String key}) async => values[key];
  @override
  Future<void> setItem({required String key, required String value}) async {
    values[key] = value;
  }

  @override
  Future<void> removeItem({required String key}) async {
    values.remove(key);
  }
}

void main() {
  group('Client configuration', () {
    void configure(String key, {String url = 'https://example.supabase.co'}) {
      dotenv.testLoad(fileInput: 'SUPABASE_URL=$url\nSUPABASE_ANON_KEY=$key');
    }

    test('accepts anon JWT and publishable key', () {
      for (final key in [jwt('anon'), 'sb_publishable_example']) {
        configure(key);
        expect(SupabaseConfig.validate, returnsNormally);
      }
    });
    test('rejects elevated keys without leaking them', () {
      for (final key in [jwt('service_role'), 'sb_secret_private']) {
        configure(key);
        expect(
            SupabaseConfig.validate,
            throwsA(isA<StateError>().having(
                (e) => e.toString().contains(key), 'leaks key', false)));
      }
    });
    test('rejects missing or malformed key', () {
      for (final key in ['', 'invalid']) {
        configure(key);
        expect(SupabaseConfig.validate, throwsStateError);
      }
    });
    test('rejects non HTTPS URL', () {
      configure(jwt('anon'), url: 'http://example.com');
      expect(SupabaseConfig.validate, throwsStateError);
    });
  });

  group('Lyrics synchronization', () {
    test(
        'parses Vietnamese, fractional seconds and repeated timestamps in order',
        () {
      final lines = LrcParser.parse(
          '[ar:Demo]\n[00:05.25]Chào bạn\n[00:01][00:03.125]Âm nhạc\n[00:02.5]Hai');
      expect(lines.map((e) => e.timestamp.inMilliseconds),
          [1000, 2500, 3125, 5250]);
      expect(lines.first.lyrics, 'Âm nhạc');
      expect(lines.last.lyrics, 'Chào bạn');
    });
    test(
        'finds line before start, at boundary, after end and after backward seek',
        () {
      final lines = LrcParser.parse('[00:01.00]One\n[00:02.00]Two');
      expect(LrcParser.findCurrentLineIndex(lines, Duration.zero), -1);
      expect(
          LrcParser.findCurrentLineIndex(lines, const Duration(seconds: 2)), 1);
      expect(LrcParser.findCurrentLineIndex(lines, const Duration(seconds: 20)),
          1);
      expect(
          LrcParser.findCurrentLineIndex(lines, const Duration(seconds: 1)), 0);
    });
    test('empty and malformed lyrics do not crash', () {
      expect(LrcParser.parse('invalid\n[00:99.1]Bad'), isEmpty);
      expect(LrcParser.findCurrentLineIndex([], Duration.zero), -1);
    });
  });

  group('Authentication with mocked HTTP (no real Supabase writes)', () {
    test('confirmation signup sends metadata without client profile insert',
        () async {
      final requests = <http.Request>[];
      final client = SupabaseClient('https://example.supabase.co', 'test-key',
          authOptions: AuthClientOptions(pkceAsyncStorage: MemoryAuthStorage()),
          httpClient: MockClient((request) async {
        requests.add(request);
        return http.Response(
            jsonEncode({
              'id': '00000000-0000-0000-0000-000000000001',
              'aud': 'authenticated',
              'email': 'demo@example.com',
              'created_at': '2026-01-01T00:00:00Z'
            }),
            200,
            headers: {'content-type': 'application/json'});
      }));
      final result = await AuthSupabaseServiceImpl(client: client).signup(
          CreateUserReq(
              fullName: 'Demo',
              email: 'demo@example.com',
              password: 'example-password'));
      result.fold((error) => fail(error.toString()), (_) {});
      expect(requests, hasLength(1));
      expect(requests.single.url.path, '/auth/v1/signup');
      expect(jsonDecode(requests.single.body)['data']['name'], 'Demo');
      result.fold((_) => fail('signup failed'),
          (message) => expect(message, contains('verify')));
      await client.dispose();
    });
    test('anonymous user cannot become admin using an owner email', () async {
      var requests = 0;
      final client = SupabaseClient('https://example.supabase.co', 'test-key',
          authOptions: AuthClientOptions(pkceAsyncStorage: MemoryAuthStorage()),
          httpClient: MockClient((_) async {
        requests++;
        return http.Response('true', 200);
      }));
      expect(
          await AdminSupabaseServiceImpl(client: client)
              .isAdmin('owner@example.com'),
          false);
      expect(requests, 0);
      await client.dispose();
    });
  });
  group('Database and role regression with mocked HTTP', () {
    SupabaseClient makeClient(http.Client httpClient) => SupabaseClient(
          'https://example.supabase.co',
          'test-key',
          authOptions: AuthClientOptions(
              pkceAsyncStorage: MemoryAuthStorage(), autoRefreshToken: false),
          httpClient: httpClient,
        );
    test('empty songs lists are successful and do not perform writes',
        () async {
      final requests = <http.Request>[];
      final client = makeClient(MockClient((request) async {
        requests.add(request);
        return http.Response('[]', 200,
            request: request, headers: {'content-type': 'application/json'});
      }));
      expect(await client.from('Songs').select(), isEmpty);
      requests.clear();
      final service = SongSupabaseServiceImpl(client: client);
      for (final result in [
        await service.getNewsSongs(),
        await service.getPlayList(),
        await service.searchSongs('demo')
      ]) {
        result.fold(
            (e) => fail(e.toString()), (songs) => expect(songs, isEmpty));
      }
      expect(requests.every((r) => r.method == 'GET'), true);
      await client.dispose();
    });
    test('search punctuation stays within quoted PostgREST patterns', () async {
      late http.Request sent;
      final client = makeClient(MockClient((request) async {
        sent = request;
        return http.Response('[]', 200,
            request: request, headers: {'content-type': 'application/json'});
      }));
      final result =
          await SongSupabaseServiceImpl(client: client).searchSongs('a,b"%_');
      expect(result.isRight(), true);
      final filter = sent.url.queryParameters['or']!;
      expect(filter, contains(r'a,b\"\%\_'));
      expect(filter, startsWith('(title.ilike."%'));
      await client.dispose();
    });
    test('delete denied or missing row is reported as failure', () async {
      final client = makeClient(MockClient((_) async => http.Response(
            '{"code":"PGRST116","message":"No rows returned"}',
            406,
            headers: {'content-type': 'application/json'},
          )));
      expect(
          (await AdminSupabaseServiceImpl(client: client).deleteSong('missing'))
              .isLeft(),
          true);
      await client.dispose();
    });
    for (final response in ['true', 'false', 'denied']) {
      test('authenticated admin follows database result: $response', () async {
        final paths = <String>[];
        final client = makeClient(MockClient((request) async {
          paths.add(request.url.path);
          if (request.url.path.endsWith('/token')) {
            return http.Response(
                jsonEncode({
                  'access_token': jwt('authenticated'),
                  'refresh_token': 'mock-refresh',
                  'token_type': 'bearer',
                  'expires_in': 3600,
                  'user': {
                    'id': '00000000-0000-0000-0000-000000000001',
                    'aud': 'authenticated',
                    'email': 'demo@example.com',
                    'created_at': '2026-01-01T00:00:00Z'
                  }
                }),
                200,
                headers: {'content-type': 'application/json'});
          }
          return http.Response(
              response == 'denied' ? '{"message":"denied"}' : response,
              response == 'denied' ? 403 : 200,
              request: request,
              headers: {'content-type': 'application/json'});
        }));
        await client.auth.signInWithPassword(
            email: 'demo@example.com', password: 'mock-only');
        expect(
            await AdminSupabaseServiceImpl(client: client)
                .isAdmin('any@example.com'),
            response == 'true');
        expect(paths.last, '/rest/v1/rpc/is_admin');
        await client.dispose();
      });
    }
  });
}
