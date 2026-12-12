import 'dart:async';
import 'support/web_plugins_stub.dart'
    if (dart.library.js_interop) 'support/web_plugins.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotify/core/config/jamendo_config.dart';
import 'package:spotify/data/repositories/jamendo_repository_impl.dart';
import 'package:spotify/data/services/jamendo_api_service.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:spotify/domain/repositories/jamendo_repository.dart';
import 'package:spotify/domain/usecases/get_jamendo_tracks_usecase.dart';
import 'package:spotify/presentation/jamendo/widgets/jamendo_discover.dart';
import 'package:spotify/presentation/song_player/bloc/song_player_cubit.dart';
import 'package:spotify/presentation/song_player/bloc/song_player_state.dart';
import 'package:spotify/presentation/song_player/pages/song_player.dart';

class ObservedRepository implements JamendoRepository {
  final JamendoRepository delegate;
  List<SongEntity>? tracks;
  String? error;
  int calls = 0;
  ObservedRepository(this.delegate);

  @override
  Future<Either<String, List<SongEntity>>> getTracks(
      {String query = ''}) async {
    calls++;
    final result = await delegate.getTracks(query: query);
    result.fold((message) => error = message, (value) => tracks = value);
    return result;
  }
}

Future<void> waitFor(WidgetTester tester, bool Function() ready) async {
  for (var i = 0; i < 120 && !ready(); i++) {
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 250)));
    await tester.pump();
  }
  expect(ready(), true,
      reason: 'Live Chrome smoke condition did not become ready.');
}

void main() {
  testWidgets('live Chrome: real catalog, cover, stream load, seek and search',
      (tester) async {
    registerAudioPlugins();
    tester.view.physicalSize = const Size(1280, 960);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final api = JamendoApiService();
    final repo = ObservedRepository(JamendoRepositoryImpl(api));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: JamendoDiscover(
                    getTracks: GetJamendoTracksUseCase(repo))))));
    await waitFor(tester, () => repo.tracks != null || repo.error != null);
    expect(repo.error, isNull);
    expect(repo.tracks, hasLength(20));
    final first = repo.tracks!.first;
    await tester.pump();
    expect(find.text(first.title), findsWidgets);
    expect(first.url, startsWith('https://'));
    expect(first.source, SongSource.jamendo);

    // This observes an actual decoded network image, not just an Image widget.
    final image = tester.widget<Image>(find.byType(Image).first);
    final decoded = Completer<bool>();
    final imageStream = image.image.resolve(ImageConfiguration.empty);
    final listener = ImageStreamListener((info, _) {
      if (!decoded.isCompleted) decoded.complete(info.image.width > 0);
    }, onError: (_, stack) {
      if (!decoded.isCompleted) decoded.complete(false);
    });
    imageStream.addListener(listener);
    await waitFor(tester, () => decoded.isCompleted);
    expect(await decoded.future, true);
    imageStream.removeListener(listener);
    debugPrint('LIVE_CHECK: 20 real tracks rendered; network cover decoded.');

    await tester.tap(find.byTooltip('Open player').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final playerContext = tester.element(
        find.byType(BlocBuilder<SongPlayerCubit, SongPlayerState>).first);
    final cubit = playerContext.read<SongPlayerCubit>();
    await waitFor(
        tester,
        () =>
            cubit.state is SongPlayerLoaded ||
            cubit.state is SongPlayerFailure);
    expect(cubit.state, isA<SongPlayerLoaded>());
    expect(cubit.totalDuration.inSeconds, greaterThan(0));
    await tester
        .runAsync(() => cubit.seekToPosition(const Duration(seconds: 10)));
    await tester.pump();
    expect(cubit.currentPosition.inSeconds, 10);
    expect(find.text('Lyrics unavailable'),
        findsOneWidget);
    debugPrint(
        'LIVE_CHECK: real audio loaded in Chrome decoder; duration and seek available. Audible playback not asserted.');

    // Returning closes the actual decoder before selecting another track.
    Navigator.of(tester.element(find.byType(SongPlayerPage))).pop();
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.byType(SongPlayerPage), findsNothing);
    repo.tracks = null;
    await tester.enterText(find.byType(TextField), 'The.madpix.project');
    await tester.tap(find.byTooltip('Search Jamendo'));
    await tester.pump();
    await waitFor(tester, () => repo.tracks != null || repo.error != null);
    expect(repo.error, isNull);
    expect(repo.tracks, isNotEmpty);
    expect(repo.calls, 2);
    debugPrint(
        'LIVE_CHECK: real Jamendo artist search rendered; 2 metadata requests total in this smoke.');

    await tester.pumpWidget(const SizedBox.shrink());
    api.close();
  },
      skip: !kIsWeb || JamendoConfig.clientId.isEmpty,
      timeout: const Timeout(Duration(minutes: 2)));
}
