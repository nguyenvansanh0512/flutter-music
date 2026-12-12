import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotify/core/theme/app_theme.dart';
import 'package:spotify/data/services/admin_workspace_service.dart';
import 'package:spotify/presentation/admin/pages/add_edit_song.dart';
import 'package:spotify/presentation/auth/pages/signin.dart';
import 'package:spotify/presentation/library/library_pages.dart';
import 'package:spotify/presentation/library/library_cubit.dart';
import 'package:spotify/presentation/song_player/bloc/song_player_cubit.dart';
import 'package:spotify/presentation/song_player/pages/song_player.dart';
import 'package:spotify/shared/bloc/favorites/favorites_cubit.dart';
import 'package:spotify/service_locator.dart';
import 'admin_workspace_test.dart' show WorkspaceFake;
import 'global_player_test.dart' as player;
import 'multi_source_favorites_test.dart' as favorite;
import 'playlist_test.dart' as playlists;
import 'listening_test.dart' as listening;

void main() {
  for (final size in [
    const Size(320, 640),
    const Size(390, 844),
    const Size(768, 1024),
    const Size(1280, 720),
    const Size(1440, 900),
    const Size(1920, 1080)
  ]) {
    for (final scale in (size.width < 600 ? [1.0, 1.25, 1.5, 2.0] : [2.0])) {
      for (final light in [false, true]) {
        testWidgets(
            'Final UI ${size.width} scale $scale ${light ? 'light' : 'dark'}',
            (tester) async {
          await sl.reset();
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
          final api = WorkspaceFake();
          sl.registerSingleton<AdminWorkspaceService>(api);
          final favRepo = favorite.MemoryFavorites();
          final f = FavoritesCubit(favRepo, observeAuth: false);
          sl.registerSingleton<FavoritesCubit>(f);
            final libraryRepo = playlists.MemoryPlaylists();
          final store = LibraryCubit(libraryRepo);
          sl.registerSingleton<LibraryCubit>(store);
          final p = SongPlayerCubit(audioPlayer: player.TrackedDecoder());
          sl.registerSingleton<SongPlayerCubit>(p);
          await tester.runAsync(() => p.selectSong(listening.track));
          final pages = <String, Widget>{
            'signin': const SigninPage(),
            'library': const YourLibraryPage(),
            'player':
                SongPlayerPage(songEntity: listening.track, resumeOnly: true),
            'upload': const AddEditSongPage()
          };
          for (final page in pages.entries) {
            final key = GlobalKey();
            await tester.pumpWidget(MaterialApp(
                key: ValueKey(page.key),
                theme: light ? AppTheme.lightTheme : AppTheme.darkTheme,
                builder: (_, child) => MediaQuery(
                    data: MediaQueryData(
                        size: size,
                        textScaler: TextScaler.linear(scale),
                        disableAnimations: true),
                    child: RepaintBoundary(key: key, child: child!)),
                home: page.value));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull,
                reason: '${page.key} $size $scale');
            if (const bool.fromEnvironment('FINAL_SCREENSHOTS')) {
              await tester.runAsync(() async {
                final img = await (key.currentContext!.findRenderObject()
                        as RenderRepaintBoundary)
                    .toImage();
                final bytes =
                    await img.toByteData(format: ui.ImageByteFormat.png);
                final file = File(
                    'docs/screenshots/prompt11/fixture-${page.key}-${size.width.toInt()}-$scale-${light ? 'light' : 'dark'}.png');
                await file.parent.create(recursive: true);
                await file.writeAsBytes(bytes!.buffer.asUint8List());
                img.dispose();
              });
            }
          }
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
          await tester.runAsync(() async {
            await p.close();
            await f.close();
            await store.close();
            await favRepo.changes.close();
            await libraryRepo.changes.close();
            await api.events.close();
          });
          await sl.reset();
        });
      }
    }
  }
}
