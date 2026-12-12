import 'dart:async';
import 'dart:convert';
import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:spotify/data/services/auth_supabase_service.dart';
import 'package:spotify/data/services/jamendo_api_service.dart';
import 'package:spotify/data/repositories/catalog_repository_impl.dart';
import 'package:spotify/data/repositories/favorites_repository_impl.dart';
import 'package:spotify/data/repositories/playlist_repository_impl.dart';
import 'package:spotify/data/models/signin_user_req.dart';
import 'package:spotify/domain/entities/catalog.dart';
import 'package:spotify/domain/entities/user_entity.dart';
import 'package:spotify/domain/usecases/get_user_usecase.dart';
import 'package:spotify/presentation/profile/bloc/profile_info_cubit.dart';
import 'package:spotify/presentation/profile/bloc/profile_info_state.dart';
import 'package:spotify/presentation/song_player/bloc/song_player_cubit.dart';
import 'multi_source_favorites_test.dart' as old;
import 'global_player_test.dart' as player;
import 'listening_test.dart' as listening;

class DeferredProfile extends GetUserUseCase {
  final requests = <Completer<Either>>[];
  @override
  Future<Either> call({params}) {
    final pending = Completer<Either>();
    requests.add(pending);
    return pending.future;
  }
}

class SpeedDecoder extends player.TrackedDecoder {
  double playbackSpeed = 1;
  @override
  Future<void> setSpeed(double speed) async {
    playbackSpeed = speed;
  }
}

void main() {
  test(
      'profile clears loaded private metadata on logout, ignores stale response',
      () async {
    String? owner = 'A';
    final auth = StreamController<String?>.broadcast(sync: true);
    final use = DeferredProfile();
    final c = ProfileInfoCubit(
        userId: () => owner, changes: auth.stream, useCase: use);
    final first = c.getUser();
    owner = 'B';
    auth.add(owner);
    expect(use.requests.length, 2);
    use.requests[1].complete(Right(UserEntity(fullName: 'Account B')));
    await player.flush();
    use.requests[0].complete(Right(UserEntity(fullName: 'Account A')));
    await first;
    expect((c.state as ProfileInfoLoaded).userEntity.fullName, 'Account B');
    owner = null;
    auth.add(null);
    expect(c.state, isA<ProfileInfoFailure>());
    await c.close();
    await auth.close();
  });
  test('profile request completing after logout does not reappear', () async {
    String? owner = 'A';
    final auth = StreamController<String?>.broadcast(sync: true);
    final use = DeferredProfile();
    final c = ProfileInfoCubit(
        userId: () => owner, changes: auth.stream, useCase: use);
    final load = c.getUser();
    owner = null;
    auth.add(null);
    use.requests.single.complete(Right(UserEntity(fullName: 'Account A')));
    await load;
    expect(c.state, isA<ProfileInfoFailure>());
    await c.close();
    await auth.close();
  });
  test('unknown Auth exception never forwards backend sensitive text',
      () async {
    for (final network in [false, true]) {
      final client = SupabaseClient('https://example.supabase.co', 'test-key',
          httpClient: MockClient((r) async {
        if (network) throw StateError('private-password-and-header');
        return http.Response(
            jsonEncode(
                {'msg': 'private-password-and-header', 'code': 'unexpected'}),
            400);
      }));
      final result = await AuthSupabaseServiceImpl(client: client).signin(
          SigninUserReq(
              email: 'fixture@example.test', password: 'fixture-only'));
      expect(result.isLeft(), true);
      result.fold(
          (e) => expect(
              e.toString(), isNot(contains('private-password-and-header'))),
          (_) => fail('unexpected authentication'));
      await client.dispose();
    }
  });
  for (final feature in ['catalog', 'favorites', 'playlist', 'profile']) {
    test('$feature slow read ends safely and supports retry', () async {
      var slow = true;
      late http.Request request;
      final pending = Completer<http.Response>();
      final client = await old.signedClient((r) async {
        request = r;
        if (slow) return pending.future;
        return old.response(r, []);
      });
      final api =
          JamendoApiService(devDirect: false, sessionScope: () => old.uid);
      const timeout = Duration(milliseconds: 5);
      final catalog = CatalogRepositoryImpl(
          client: client, jamendo: api, readTimeout: timeout);
      final favorites = FavoritesRepositoryImpl(
          client: client, jamendo: api, readTimeout: timeout);
      final playlists = PlaylistRepositoryImpl(
          client: client, jamendo: api, readTimeout: timeout);
      Future<Either> read() => switch (feature) {
            'catalog' => catalog.load(const CatalogQuery()),
            'favorites' => favorites.getKeys(),
            'playlist' => playlists.list(),
            _ => AuthSupabaseServiceImpl(client: client, readTimeout: timeout)
                .getUser()
          };
      final result = await read();
      expect(result.isLeft(), true);
      pending.complete(old.response(request, []));
      slow = false;
      if (feature != 'profile') expect((await read()).isRight(), true);
      await client.dispose();
      api.close();
    });
  }
  test('user switch resets speed so decoder and history wall time agree',
      () async {
    final clock = listening.Clock();
    final first = SpeedDecoder(), second = SpeedDecoder();
    var count = 0;
    final c = SongPlayerCubit(
        tracker: clock.tracker,
        userId: () => clock.repo.user,
        userChanges: clock.repo.changes.stream,
        audioPlayerFactory: () => count++ == 0 ? first : second);
    await c.selectSong(listening.track, autoPlay: true);
    await player.flush();
    await c.setSpeed(2);
    clock.repo.user = 'new-owner';
    clock.repo.changes.add('new-owner');
    await player.flush();
    await c.selectSong(listening.track, autoPlay: true);
    await player.flush();
    expect(second.playbackSpeed, 1);
    for (var i = 1; i <= 5; i++) {
      clock.ms += 1000;
      second.positions.add(Duration(seconds: i));
      await player.flush();
    }
    expect(clock.tracker.listenedMs, 5000);
    expect(count, 2);
    expect(first.disposals, 1);
    await c.close();
    await clock.close();
  });
}
