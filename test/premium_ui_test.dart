import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:spotify/presentation/song_player/bloc/song_player_state.dart';
import 'package:spotify/domain/entities/catalog.dart';
import 'package:spotify/domain/entities/user_entity.dart';
import 'package:spotify/domain/usecases/get_user_usecase.dart';
import 'package:spotify/domain/usecases/get_favorite_songs_usecase.dart';
import 'package:spotify/domain/usecases/admin/get_all_songs_admin_usecase.dart';
import 'package:spotify/presentation/admin/pages/admin_dashboard.dart';
import 'package:spotify/presentation/catalog/catalog_admin.dart';
import 'package:spotify/presentation/profile/pages/profile.dart';
import 'package:spotify/presentation/auth/pages/signup.dart';
import 'package:spotify/shared/bloc/favorites/favorites_cubit.dart';
import 'multi_source_favorites_test.dart' as favorites;
// UI fixtures are local test data only. They never enter the application or cloud.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:spotify/data/services/admin_workspace_service.dart';
import 'admin_workspace_test.dart' show WorkspaceFake;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotify/core/theme/app_theme.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:spotify/domain/repositories/catalog_repository.dart';
import 'package:spotify/domain/usecases/get_jamendo_tracks_usecase.dart';
import 'package:spotify/domain/usecases/get_playlist_usecase.dart';
import 'package:spotify/presentation/auth/pages/signin.dart';
import 'package:spotify/presentation/catalog/catalog_pages.dart';
import 'package:spotify/presentation/home/pages/home.dart';
import 'package:spotify/presentation/library/library_cubit.dart';
import 'package:spotify/presentation/library/library_pages.dart';
import 'package:spotify/presentation/shell/application_frame.dart';
import 'package:spotify/presentation/song_player/bloc/song_player_cubit.dart';
import 'package:spotify/presentation/song_player/pages/song_player.dart';
import 'package:spotify/presentation/song_player/widgets/playback_ui.dart';
import 'package:spotify/shared/widgets/music_ui.dart';
import 'package:spotify/service_locator.dart';
import 'global_player_test.dart' as player;
import 'jamendo_test.dart' as jamendo;
import 'playlist_test.dart' as playlists;
import 'catalog_test.dart' as catalog;

final tracks = List.generate(
    8,
    (i) => SongEntity(
        title: i == 0
            ? 'Bình yên giữa những ngày thành phố rất dài'
            : 'Giai điệu của ngày ${i + 1}',
        artist: 'Nghệ sĩ độc lập Việt Nam',
        album: 'Những miền âm thanh',
        artistId: catalog.artistId,
        albumId: catalog.albumId,
        duration: 183,
        releaseDate: DateTime.utc(2026),
        isFavorite: false,
        songId: 'fixture-$i',
        url: 'https://audio.example/$i.mp3'));

class LocalTracks extends GetPlayListUseCase {
  @override
  Future<Either> call({params}) async => Right(tracks.take(3).toList());
}

Future<void> capture(WidgetTester tester, GlobalKey key, String name) async {
  if (!const bool.fromEnvironment('UI_SCREENSHOTS')) return;
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    const set =
        String.fromEnvironment('UI_SCREENSHOT_SET', defaultValue: 'fixture');
    var file = File('docs/screenshots/prompt08/$set-$name.png');
    if (await file.exists()) {
      file = File(
          'docs/screenshots/prompt08/$set-$name-${DateTime.now().microsecondsSinceEpoch}.png');
    }
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

// Static idle state for visual fixtures; behavioral player tests use TrackedDecoder.
class PreviewIdlePlayer extends Cubit<SongPlayerState>
    implements SongPlayerCubit {
  PreviewIdlePlayer()
      : super(SongPlayerLoaded(
            position: Duration.zero,
            duration: Duration.zero,
            isPlaying: false));
  @override
  SongEntity? get currentSong => null;
  @override
  double get currentVolume => .5;
  @override
  Future<void> resetSession() async {}
  @override
  void checkSleep() {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class PreviewAccount extends GetUserUseCase {
  @override
  Future<Either> call({params}) async => Right(
      UserEntity(fullName: 'Người yêu âm nhạc', email: 'preview@example.test'));
}

class PreviewAdminSongs extends GetAllSongsAdminUseCase {
  @override
  Future<Either> call({params}) async => Right(tracks.take(3).toList());
}

void main() {
  setUp(() async {
    await sl.reset();
    frameSurface.value = 'music';
    frameSelection.value = 'home';
    fullPlayerVisible.value = false;
  });
  tearDown(() async {
    await sl.reset();
    frameSurface.value = 'auth';
  });
  for (final size in [
    const Size(1920, 1080),
    const Size(1440, 900),
    const Size(1280, 720),
    const Size(1024, 768),
    const Size(768, 1024),
    const Size(390, 844),
    const Size(360, 800),
    const Size(320, 640)
  ]) {
    testWidgets(
        'Home shell and Full Player fit ${size.width.toInt()}x${size.height.toInt()}',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final fonts = FontLoader('Inter')
        ..addFont(rootBundle.load('assets/fonts/Inter-Variable.ttf'));
      await tester.runAsync(fonts.load);
      final icons = FontLoader('MaterialIcons')
        ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
      await tester.runAsync(icons.load);
      final decoder = player.TrackedDecoder();
      final p = SongPlayerCubit(audioPlayer: decoder);
      sl.registerSingleton<SongPlayerCubit>(p);
      sl.registerSingleton<GetPlayListUseCase>(LocalTracks());
      final repo = playlists.MemoryPlaylists();
      final library = LibraryCubit(repo);
      sl.registerSingleton<LibraryCubit>(library);
      await library.load();
      sl.registerSingleton<GetJamendoTracksUseCase>(GetJamendoTracksUseCase(
          jamendo.FakeRepository((_) async => Right(tracks))));
      await tester.runAsync(() async {
        await p.selectSong(tracks.first, contextQueue: tracks);
        await p.playSong();
      });
      decoder.positions.add(const Duration(seconds: 17));
      final key = GlobalKey();
      await tester.pumpWidget(MaterialApp(
          theme: AppTheme.darkTheme,
          navigatorKey: playbackNavigatorKey,
          navigatorObservers: [playbackRouteObserver, frameRouteObserver],
          builder: (context, child) =>
              RepaintBoundary(key: key, child: PlaybackShell(child: child!)),
          home: const HomePage()));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('mini-open')), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(find.byType(NavigationBar),
          size.width < 600 ? findsOneWidget : findsNothing);
      if (size.width >= 1024) {
        expect(find.text('YOUR PLAYLISTS'), findsOneWidget);
      }
      await capture(
          tester, key, 'home-${size.width.toInt()}x${size.height.toInt()}');
      await tester.tap(find.byKey(const Key('mini-open')));
      await tester.pumpAndSettle();
      expect(find.byType(SongPlayerPage), findsOneWidget);
      expect(find.text('00:17'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await capture(
          tester, key, 'player-${size.width.toInt()}x${size.height.toInt()}');
      expect(decoder.loads.length, 1);
      expect(p.isPlaying, isTrue);
      await tester.runAsync(p.close);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await library.close();
        await repo.changes.close();
      });
    });
  }
  testWidgets(
      'Auth validation, password visibility, keyboard and light theme at 320px',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
        MaterialApp(theme: AppTheme.lightTheme, home: const SigninPage()));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Sign in').first);
    await tester.tap(find.text('Sign in').first);
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid email'), findsOneWidget);
    expect(find.text('Enter your password'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Show password'));
    await tester.tap(find.byTooltip('Show password'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Hide password'), findsOneWidget);
    await tester.tap(find.byType(TextFormField).first);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(
        tester
            .widgetList<EditableText>(find.byType(EditableText))
            .where((e) => e.focusNode.hasFocus)
            .length,
        1);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
      'Search filters and clear submit only explicitly; isolated errors retain retry',
      (tester) async {
    final repo = catalog.MemoryCatalog();
    sl.registerSingleton<CatalogRepository>(repo);
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.darkTheme, home: const UnifiedSearchPage()));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Âm thanh');
    expect(repo.calls, isEmpty);
    await tester.tap(find.text('artists'));
    await tester.pumpAndSettle();
    expect(repo.calls.length, 2);
    expect(repo.calls.every((q) => q.kind.name == 'artists'), isTrue);
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pump();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty);
    expect(repo.calls.length, 2);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
      'Queue stays bound to decoder and session reset clears private playback',
      (tester) async {
    final decoder = player.TrackedDecoder();
    final p = SongPlayerCubit(audioPlayer: decoder);
    sl.registerSingleton<SongPlayerCubit>(p);
    await tester.runAsync(() =>
        p.selectSong(tracks.first, contextQueue: tracks.take(2).toList()));
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.darkTheme, home: PlaybackQueuePage(cubit: p)));
    await tester.pumpAndSettle();
    expect(find.text('NOW PLAYING'), findsOneWidget);
    expect(find.text('UP NEXT'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear upcoming'));
    await tester.pumpAndSettle();
    expect(p.queue.length, 1);
    await tester.runAsync(() => p.resetSession());
    await tester.pumpAndSettle();
    expect(find.text('The stage is yours.'), findsOneWidget);
    expect(p.currentSong, isNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(p.close);
  });
  testWidgets(
      'Artwork fallback and loading empty error components survive long Vietnamese text',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    int retries = 0;
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(
            body: ListView(children: [
          const MusicArtwork(
              size: 80, url: 'https://missing.example/cover.png'),
          const LoadingSkeleton(count: 1),
          MusicErrorState(
              message:
                  'Kết nối bị gián đoạn, hãy thử lại để tiếp tục nghe nhạc.',
              retry: () => retries++),
          const MusicEmptyState(
              title: 'Bộ sưu tập của bạn đang chờ những giai điệu mới')
        ]))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Retry'));
    expect(retries, 1);
    expect(find.byType(CustomPaint), findsWidgets);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
      'Mobile playlist editor uses sheet and prevents empty-name writes',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = playlists.MemoryPlaylists();
    final c = LibraryCubit(repo);
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.darkTheme,
        home: Builder(
            builder: (context) => Scaffold(
                body: TextButton(
                    onPressed: () => editPlaylist(context, c),
                    child: const Text('Open editor'))))));
    await tester.tap(find.text('Open editor'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(repo.writes, 0);
    expect(find.textContaining('Name must'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await c.close();
      await repo.changes.close();
    });
  });

  testWidgets(
      'Desktop and mobile navigation preserve player and loaded search state',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = playlists.MemoryPlaylists();
    final library = LibraryCubit(repo);
    sl.registerSingleton<LibraryCubit>(library);
    sl.registerSingleton<GetPlayListUseCase>(LocalTracks());
    sl.registerSingleton<GetJamendoTracksUseCase>(GetJamendoTracksUseCase(
        jamendo.FakeRepository((_) async => Right(tracks))));
    final metadata = catalog.MemoryCatalog();
    sl.registerSingleton<CatalogRepository>(metadata);
    final decoder = player.TrackedDecoder();
    final p = SongPlayerCubit(audioPlayer: decoder);
    sl.registerSingleton<SongPlayerCubit>(p);
    await tester.runAsync(() => p.selectSong(tracks.first));
    decoder.positions.add(const Duration(seconds: 17));
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.darkTheme,
        navigatorKey: playbackNavigatorKey,
        navigatorObservers: [playbackRouteObserver, frameRouteObserver],
        builder: (context, child) => PlaybackShell(child: child!),
        home: const HomePage()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Search').first);
    await tester.pumpAndSettle();
    expect(find.byType(UnifiedSearchPage), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Không mất tìm kiếm');
    expect(metadata.calls, isEmpty);
    await tester.tap(find.byKey(const Key('mini-open')));
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.byType(SongPlayerPage))).pop();
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Không mất tìm kiếm');
    expect(decoder.loads.length, 1);
    expect(p.currentPosition.inSeconds, 17);
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Library').last);
    await tester.pumpAndSettle();
    expect(find.byType(YourLibraryPage), findsOneWidget);
    expect(p.currentSong!.identity, tracks.first.identity);
    expect(decoder.disposals, 0);
    await tester.runAsync(p.close);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await library.close();
      await repo.changes.close();
    });
  });

  for (final size in [const Size(1440, 900), const Size(390, 844)]) {
    testWidgets('Secondary page visual fixtures at ${size.width.toInt()}px',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final font = FontLoader('Inter')
        ..addFont(rootBundle.load('assets/fonts/Inter-Variable.ttf'));
      await tester.runAsync(font.load);
      final icons = FontLoader('MaterialIcons')
        ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
      await tester.runAsync(icons.load);
      final libRepo = playlists.MemoryPlaylists()
        ..saved = [
          playlists.playlist(name: 'Những ngày bình yên'),
          playlists.playlist(id: 'second', name: 'Đêm thành phố')
        ];
      final library = LibraryCubit(libRepo);
      sl.registerSingleton<LibraryCubit>(library);
      await library.load();
      final metadata = catalog.MemoryCatalog()
        ..read = (q) async => q.kind == CatalogKind.songs
            ? Right(CatalogPage(songs: tracks.take(3).toList()))
            : Right(CatalogPage(entries: [
                CatalogEntry(
                    id: q.kind == CatalogKind.artists
                        ? catalog.artistId
                        : q.kind == CatalogKind.albums
                            ? catalog.albumId
                            : catalog.genreId,
                    name: q.kind == CatalogKind.artists
                        ? 'Nghệ sĩ độc lập Việt Nam'
                        : q.kind == CatalogKind.albums
                            ? 'Những miền âm thanh'
                            : 'Acoustic',
                    source: SongSource.supabase,
                    kind: q.kind,
                    description: 'Một bộ sưu tập của những giai điệu bình yên.')
              ]));
      sl.registerSingleton<CatalogRepository>(metadata);
      final p = PreviewIdlePlayer();
      sl.registerSingleton<SongPlayerCubit>(p);
      sl.registerSingleton<GetAllSongsAdminUseCase>(PreviewAdminSongs());
      final adminFixture = WorkspaceFake();
      sl.registerSingleton<AdminWorkspaceService>(adminFixture,
          dispose: (v) => adminFixture.events.close());
      sl.registerSingleton<GetUserUseCase>(PreviewAccount());
      final favRepo = favorites.MemoryFavorites()
        ..pageSongs = tracks.take(3).toList();
      final f = FavoritesCubit(favRepo, observeAuth: false);
      sl.registerSingleton<FavoritesCubit>(f);
      sl.registerSingleton<GetFavoriteSongsUseCase>(
          GetFavoriteSongsUseCase(repository: favRepo));
      final pages = <String, Widget>{
        'signin': const SigninPage(),
        'register': const SignupPage(),
        'artist': CatalogDetailPage(entry: catalog.artist()),
        'album': CatalogDetailPage(
            entry: CatalogEntry(
                id: catalog.albumId,
                name: 'Những miền âm thanh',
                source: SongSource.supabase,
                kind: CatalogKind.albums)),
        'library': const YourLibraryPage(),
        'playlist': const PlaylistDetailPage(id: playlists.pid),
        'profile': const ProfilePage(),
        'admin': const AdminDashboardPage(),
        'catalog-admin': const CatalogAdminPage()
      };
      for (final page in pages.entries) {
        final key = GlobalKey();
        frameSurface.value = page.key.contains('admin') ? 'admin' : 'music';
        frameSelection.value = switch (page.key) {
          'library' => 'library',
          'profile' => 'profile',
          'admin' => 'admin',
          'catalog-admin' => 'catalog',
          _ => 'home'
        };
        await tester.pumpWidget(MaterialApp(
            key: ValueKey(page.key),
            theme: AppTheme.darkTheme,
            builder: (context, child) =>
                RepaintBoundary(key: key, child: PlaybackShell(child: child!)),
            home: page.value));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: page.key);
        if (size.width < 600 && page.key.contains('admin')) {
          if (page.key == 'admin') {
            await tester.tap(find.byTooltip('Open navigation menu'));
            await tester.pumpAndSettle();
            expect(find.text('Songs'), findsOneWidget);
            expect(find.text('Media Management'), findsOneWidget);
            expect(find.text('Upload Center'), findsOneWidget);
            Navigator.of(tester.element(find.text('Songs'))).pop();
            await tester.pumpAndSettle();
          } else {
            expect(find.text('Artists'), findsOneWidget);
            expect(find.text('Albums'), findsOneWidget);
            expect(find.text('Genres'), findsOneWidget);
          }
        }
        await capture(tester, key,
            '${page.key}-${size.width.toInt()}x${size.height.toInt()}');
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await p.close();
      await tester.runAsync(() async {
        await library.close();
        await libRepo.changes.close();
        await f.close();
        await favRepo.changes.close();
      });
    });
  }
}
