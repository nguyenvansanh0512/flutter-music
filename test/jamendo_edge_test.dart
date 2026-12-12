import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:spotify/data/services/jamendo_api_service.dart';
import 'package:spotify/data/repositories/jamendo_repository_impl.dart';
import 'package:spotify/domain/usecases/get_jamendo_tracks_usecase.dart';
import 'package:spotify/presentation/jamendo/bloc/jamendo_cubit.dart';
import 'package:spotify/presentation/jamendo/bloc/jamendo_state.dart';

Map<String, dynamic> doc(List<dynamic> rows) => {
      'headers': {'status': 'success', 'code': 0},
      'results': rows
    };
Map<String, dynamic> row(String id) =>
    {'id': id, 'name': 'Track', 'audio': 'https://audio.example/fresh'};
void main() {
  test('default Edge refuses missing session without direct request', () async {
    var direct = 0, edge = 0;
    final api = JamendoApiService(
        client: MockClient((_) async {
          direct++;
          return http.Response('', 500);
        }),
        sessionScope: () => null,
        invoke: (body) async {
          edge++;
          return FunctionResponse(status: 200, data: doc([]));
        });
    expect((await api.getTracks()).isLeft(), true);
    expect(direct, 0);
    expect(edge, 0);
    api.close();
  });
  test('Edge list search track batch pagination use normalized operations',
      () async {
    final bodies = <Map<String, dynamic>>[];
    final api = JamendoApiService(
        sessionScope: () => 'session',
        invoke: (body) async {
          bodies.add(body);
          return FunctionResponse(status: 200, data: doc([row('42')]));
        });
    await api.getTracks();
    await api.getTracks(query: ' Việt ', offset: 20);
    await api.getByIds(['42']);
    await api.getByIds(['43', '42', '42']);
    expect(bodies.map((b) => b['operation']),
        ['popular', 'search', 'track', 'batch']);
    expect(bodies[1]['offset'], 20);
    expect(bodies[1]['query'], 'Việt');
    expect(bodies.last['ids'], ['42', '43']);
    api.close();
  });
  test('in-flight dedup across screens and fresh playback after completion',
      () async {
    var calls = 0;
    final gate = Completer<FunctionResponse>();
    final api = JamendoApiService(
        sessionScope: () => 'session',
        invoke: (_) async {
          calls++;
          if (calls == 1) return gate.future;
          return FunctionResponse(status: 200, data: doc([row('42')]));
        });
    final a = api.getByIds(['42']);
    final b = api.getByIds(['42']);
    expect(calls, 1);
    gate.complete(FunctionResponse(status: 200, data: doc([row('42')])));
    await a;
    await b;
    await api.getByIds(['42']);
    expect(calls, 2);
    api.close();
  });
  test('session scopes do not share pending requests', () async {
    var scope = 'a', calls = 0;
    final gate = Completer<FunctionResponse>();
    final api = JamendoApiService(
        sessionScope: () => scope,
        invoke: (_) async {
          calls++;
          return gate.future;
        });
    final a = api.getTracks();
    scope = 'b';
    final b = api.getTracks();
    expect(calls, 2);
    gate.complete(FunctionResponse(status: 200, data: doc([])));
    await a;
    await b;
    api.close();
  });
  test('errors never fallback direct or expose details; manual 429 cooldown',
      () async {
    for (final status in [400, 401, 403, 404, 429, 500, 502, 503, 504]) {
      var calls = 0, direct = 0;
      final api = JamendoApiService(
          devDirect: false,
          clientId: 'do-not-leak',
          client: MockClient((_) async {
            direct++;
            return http.Response('', 500);
          }),
          sessionScope: () => 'session',
          invoke: (_) async {
            calls++;
            throw FunctionException(status: status, details: {
              'error': {'code': 'UPSTREAM_UNAVAILABLE', 'retry_after': 17},
              'raw': 'do-not-leak'
            });
          });
      final result = await api.getTracks();
      result.fold((e) => expect(e, isNot(contains('do-not-leak'))),
          (_) => fail('expected error'));
      if (status == 429) {
        await api.getTracks();
        expect(calls, 1);
      }
      expect(direct, 0);
      api.close();
    }
  });
  test('Edge missing secrets and quota give actionable errors', () async {
    for (final code in ['JAMENDO_NOT_CONFIGURED', 'QUOTA_UNAVAILABLE']) {
      final api = JamendoApiService(
          sessionScope: () => 's',
          invoke: (_) async => FunctionResponse(status: 503, data: {
                'error': {'code': code}
              }));
      (await api.getTracks()).fold(
          (e) => expect(
              e, contains(code == 'QUOTA_UNAVAILABLE' ? '004' : 'secret')),
          (_) => fail('expected error'));
      api.close();
    }
  });
  test('timeout and malformed response are safe; optional metadata accepted',
      () async {
    final slow = JamendoApiService(
        timeout: const Duration(milliseconds: 1),
        sessionScope: () => 's',
        invoke: (_) => Completer<FunctionResponse>().future);
    (await slow.getTracks()).fold(
        (e) => expect(e, contains('timed out')), (_) => fail('expected error'));
    slow.close();
    final valid = doc([
      {'id': '42'}
    ]);
    for (final data in [
      null,
      doc([null]),
      doc([{}]),
      valid
    ]) {
      final api = JamendoApiService(
          sessionScope: () => 's',
          invoke: (_) async => FunctionResponse(status: 200, data: data));
      final result = await api.getTracks();
      expect(result.isRight(), identical(data, valid));
      api.close();
    }
  });
  test('invalid params are blocked before Edge invocation', () async {
    var calls = 0;
    final api = JamendoApiService(
        sessionScope: () => 's',
        invoke: (_) async {
          calls++;
          return FunctionResponse(status: 200, data: doc([]));
        });
    await api.getTracks(query: 'x' * 121);
    await api.getTracks(offset: 1001);
    await api.getByIds(List.filled(51, '42'));
    expect(calls, 0);
    api.close();
  });
  test('catalog pagination forwards offset and preserves previous tracks',
      () async {
    final offsets = <int>[];
    final api = JamendoApiService(
        sessionScope: () => 's',
        invoke: (body) async {
          final offset = body['offset'] as int;
          offsets.add(offset);
          return FunctionResponse(
              status: 200,
              data: doc(offset == 0
                  ? List.generate(20, (i) => row('${i + 1}'))
                  : [row('21')]));
        });
    final cubit =
        JamendoCubit(GetJamendoTracksUseCase(JamendoRepositoryImpl(api)));
    await cubit.load();
    await cubit.more();
    expect(offsets, [0, 20]);
    expect((cubit.state as JamendoLoaded).tracks.length, 21);
    expect((cubit.state as JamendoLoaded).hasMore, false);
    await cubit.close();
    api.close();
  });
}
