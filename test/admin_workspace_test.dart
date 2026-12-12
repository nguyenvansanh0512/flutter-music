import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:spotify/presentation/choose_mode/bloc/theme_cubit.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:spotify/core/theme/app_theme.dart';
import 'package:spotify/data/services/admin_workspace_service.dart';
import 'package:spotify/data/services/admin_supabase_service.dart';
import 'package:spotify/data/models/song_request.dart';
import 'package:spotify/domain/entities/admin_media.dart';
import 'package:spotify/domain/entities/catalog.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:spotify/domain/repositories/catalog_repository.dart';
import 'package:spotify/domain/listening/listening.dart';
import 'package:spotify/presentation/admin/admin_gate.dart';
import 'package:spotify/presentation/admin/pages/admin_workspace.dart';
import 'package:spotify/presentation/admin/pages/add_edit_song.dart';
import 'package:spotify/service_locator.dart';
import 'listening_test.dart' as history;
import 'multi_source_favorites_test.dart' as old;

class WorkspaceFake implements AdminWorkspaceService {
  @override
  String? owner = 'fixture';
  bool admin = true, fail = false, empty = false;
  Completer<Map<String, dynamic>>? gate;
  final events = StreamController<String?>.broadcast(sync: true);
  final pages = <int>[];
  @override
  Stream<String?> get changes => events.stream;
  @override
  Future<bool> authorized() async => admin && owner != null;
  @override
  Future<Map<String, dynamic>> overview() async {
    if (gate != null) return gate!.future;
    if (fail) {
      throw StateError('Admin tools require migration 010 and VERIFY_010.sql.');
    }
    return {
      'songs': empty ? 0 : 31,
      'artists': 2,
      'albums': 1,
      'genres': 1,
      'added_30_days': empty ? 0 : 3,
      'distribution': [
        {'name': 'Acoustic', 'songs': empty ? 0 : 3}
      ]
    };
  }

  @override
  Future<Map<String, dynamic>> songs(
      {String term = '',
      int offset = 0,
      String sort = 'newest',
      String? artist,
      String? album,
      String? genre}) async {
    pages.add(offset);
    return {
      'rows': empty
          ? []
          : [
              {
                'id': old.sid,
                'title': 'Bình yên giữa những ngày thành phố rất dài',
                'artist': 'Nghệ sĩ Việt Nam độc lập',
                'album': 'Những miền âm thanh',
                'duration': 195,
                'releaseDate': '2026-12-11',
                'url': 'https://example.test/native.mp3',
                'genres': ['Acoustic']
              }
            ],
      'has_more': offset == 0
    };
  }

  @override
  Future<List<Map<String, dynamic>>> media(
          String bucket, String folder, int offset) async =>
      [
        {
          'name': 'native.mp3',
          'id': 'fixture',
          'metadata': {'mimetype': 'audio/mpeg', 'size': 4096}
        }
      ];
  @override
  Future<void> deleteCatalog(String table, String id) async {}
  @override
  Future<void> logout() async {
    owner = null;
    events.add(null);
  }
}

class ThemeMemory implements Storage {
  final values = <String, dynamic>{};
  @override
  dynamic read(String key) => values[key];
  @override
  Future<void> write(String key, dynamic value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }

  @override
  Future<void> clear() async {
    values.clear();
  }

  @override
  Future<void> close() async {}
}

class CatalogFake implements CatalogRepository {
  @override
  Future<Either<String, CatalogPage>> load(CatalogQuery q) async =>
      Right(CatalogPage(entries: [
        CatalogEntry(
            id: old.sid,
            name: 'Nghệ sĩ Việt Nam — những miền âm thanh rất dài',
            source: SongSource.supabase,
            kind: q.kind)
      ]));
  @override
  Future<Either<String, String>> save(
          CatalogKind kind, Map<String, dynamic> fields,
          {String? id}) async =>
      Right(id ?? old.sid);
}

Future<void> shot(WidgetTester tester, GlobalKey key, String name) async {
  if (!const bool.fromEnvironment('ADMIN_SCREENSHOTS')) return;
  await tester.runAsync(() async {
    final img =
        await (key.currentContext!.findRenderObject() as RenderRepaintBoundary)
            .toImage();
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    final f = File('docs/screenshots/prompt10/verified/fixture-$name.png');
    await f.parent.create(recursive: true);
    await f.writeAsBytes(bytes!.buffer.asUint8List());
    img.dispose();
  });
}

Future<void> adminFonts(WidgetTester tester) async {
  final font = FontLoader('Inter')
    ..addFont(rootBundle.load('assets/fonts/Inter-Variable.ttf'));
  await tester.runAsync(font.load);
  final icons = FontLoader('MaterialIcons')
    ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
  await tester.runAsync(icons.load);
}

void main() {
  testWidgets('workspace theme menu updates shared app theme and persists',
      (tester) async {
    await sl.reset();
    HydratedBloc.storage = ThemeMemory();
    final theme = ThemeCubit();
    final api = WorkspaceFake();
    sl.registerSingleton<AdminWorkspaceService>(api);
    await tester.pumpWidget(BlocProvider.value(
        value: theme,
        child: BlocBuilder<ThemeCubit, ThemeMode>(
            builder: (_, mode) => MaterialApp(
                theme: AppTheme.lightTheme,
                darkTheme: AppTheme.darkTheme,
                themeMode: mode,
                home: const AdminGate(child: AdminWorkspace())))));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Workspace account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Light theme'));
    await tester.pumpAndSettle();
    expect(theme.state, ThemeMode.light);
    expect(Theme.of(tester.element(find.byType(Scaffold).first)).brightness,
        Brightness.light);
    final restored = ThemeCubit();
    expect(restored.state, ThemeMode.light);
    await restored.close();
    await tester.tap(find.byTooltip('Workspace account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('System theme'));
    await tester.pumpAndSettle();
    expect(theme.state, ThemeMode.system);
    await tester.pumpWidget(const SizedBox.shrink());
    await theme.close();
    await api.events.close();
    await sl.reset();
  });
  testWidgets('delete confirmation can be cancelled without mutation',
      (tester) async {
    await adminFonts(tester);
    await sl.reset();
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = WorkspaceFake();
    sl.registerSingleton<AdminWorkspaceService>(api);
    final key = GlobalKey();
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.darkTheme,
        builder: (_, child) => RepaintBoundary(key: key, child: child!),
        home: const AdminWorkspace(initialSection: 1)));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('Song actions'));
    await tester.tap(find.byTooltip('Song actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete native song?'), findsOneWidget);
    await shot(tester, key, 'confirmation-320-dark');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Delete native song?'), findsNothing);
    expect(api.pages, [0]);
    await tester.pumpWidget(const SizedBox.shrink());
    await api.events.close();
    await sl.reset();
  });
  testWidgets('upload at 320 with 150 percent text and keyboard validation',
      (tester) async {
    await adminFonts(tester);
    await sl.reset();
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = WorkspaceFake();
    sl.registerSingleton<AdminWorkspaceService>(api);
    final key = GlobalKey();
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
        builder: (_, child) => MediaQuery(
            data: const MediaQueryData(
                size: Size(320, 640), textScaler: TextScaler.linear(1.5)),
            child: RepaintBoundary(key: key, child: child!)),
        home: const AddEditSongPage()));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final field = find.byType(TextFormField).first;
    await tester.tap(field);
    await tester.pump();
    expect(tester.testTextInput.isVisible, true);
    await shot(tester, key, 'scaled-upload-320-light');
    await tester.pumpWidget(const SizedBox.shrink());
    await api.events.close();
    await sl.reset();
  });
  test('upload paths are unique, ignore user path, and send audio MIME',
      () async {
    dotenv.testLoad(
        fileInput:
            'SONGS_BUCKET=songs\nCOVERS_BUCKET=song-covers\nLYRICS_BUCKET=lyrics');
    final requests = <Uri>[];
    final types = <String?>[];
    final client = await old.signedClient((r) async {
      requests.add(r.url);
      // Storage SDK uses multipart; MIME belongs to the file part.
      types.add(
          '${r.headers['Content-Type'] ?? r.headers['content-type']} ${r.body}');
      return old.response(r, {'Key': 'mock'});
    });
    final service = AdminSupabaseServiceImpl(client: client);
    final first = await service.uploadSongFile(
        Uint8List.fromList([73, 68, 51, 4]), '../../Bình yên.mp3');
    final second = await service.uploadSongFile(
        Uint8List.fromList([73, 68, 51, 4]), '../../Bình yên.mp3');
    expect(first.isRight(), true);
    expect(second.isRight(), true);
    expect(requests[0].path, isNot(requests[1].path));
    expect(
        requests.every(
            (u) => RegExp(r'/songs/[a-f0-9]{48}\.mp3$').hasMatch(u.path)),
        true);
    expect(types.every((t) => t?.contains('audio/mpeg') == true), true);
    await client.dispose();
  });
  testWidgets('pending overview cannot restore Admin state after logout',
      (tester) async {
    await sl.reset();
    final api = WorkspaceFake()..gate = Completer<Map<String, dynamic>>();
    sl.registerSingleton<AdminWorkspaceService>(api);
    await tester.pumpWidget(
        const MaterialApp(home: AdminGate(child: AdminWorkspace())));
    await tester.pump();
    await tester.pump();
    await api.logout();
    await tester.pumpAndSettle();
    api.gate!.complete({'songs': 999, 'distribution': []});
    await tester.pumpAndSettle();
    expect(find.text('999'), findsNothing);
    expect(find.text('Admin permission required'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await api.events.close();
    await sl.reset();
  });
  test('media signatures, limits, UTF8 and LRC are validated', () {
    expect(AdminMedia.validate('audio', 'x.mp3', Uint8List(0)), isNotNull);
    expect(AdminMedia.validate('audio', 'x.mp3', Uint8List.fromList([1, 2, 3])),
        isNotNull);
    expect(
        AdminMedia.validate(
            'audio', 'x.mp3', Uint8List.fromList([73, 68, 51, 4])),
        isNull);
    expect(
        AdminMedia.validate(
            'audio', 'x.wav', Uint8List.fromList([73, 68, 51, 4])),
        isNotNull);
    expect(
        AdminMedia.validate(
            'cover', 'x.png', Uint8List.fromList([255, 216, 255])),
        isNotNull);
    expect(
        AdminMedia.validate(
            'cover', 'x.jpg', Uint8List.fromList([255, 216, 255, 1])),
        isNull);
    expect(
        AdminMedia.validate('lyrics', 'x.lrc',
            Uint8List.fromList(utf8.encode('[00:12.30]Bình yên'))),
        isNull);
    expect(
        AdminMedia.validate('lyrics', 'x.lrc', Uint8List.fromList([255, 254])),
        isNotNull);
    expect(
        AdminMedia.validate(
            'lyrics', 'x.lrc', Uint8List.fromList('plain lyrics'.codeUnits)),
        isNotNull);
    expect(AdminMedia.mime('Nhạc.WAV'), 'audio/wav');
    expect(
        AdminMedia.validate('cover', 'big.png', Uint8List(5 * 1024 * 1024 + 1)),
        isNotNull);
  });
  testWidgets('guard denies nonadmin, clears child on logout and rechecks user',
      (tester) async {
    await sl.reset();
    final api = WorkspaceFake()..admin = false;
    sl.registerSingleton<AdminWorkspaceService>(api);
    await tester.pumpWidget(
        const MaterialApp(home: AdminGate(child: Text('private workspace'))));
    await tester.pumpAndSettle();
    expect(find.text('private workspace'), findsNothing);
    expect(find.text('Admin permission required'), findsOneWidget);
    api.admin = true;
    await tester.tap(find.text('Check access again'));
    await tester.pumpAndSettle();
    expect(find.text('private workspace'), findsOneWidget);
    await api.logout();
    await tester.pumpAndSettle();
    expect(find.text('private workspace'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await api.events.close();
    await sl.reset();
  });
  testWidgets('song pagination is bounded and next/previous query server',
      (tester) async {
    await sl.reset();
    final api = WorkspaceFake();
    sl.registerSingleton<AdminWorkspaceService>(api);
    await tester
        .pumpWidget(const MaterialApp(home: AdminWorkspace(initialSection: 1)));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Next'));
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(api.pages, [0, 25]);
    await tester.ensureVisible(find.text('Previous'));
    await tester.tap(find.text('Previous'));
    await tester.pumpAndSettle();
    expect(api.pages, [0, 25, 0]);
    await tester.pumpWidget(const SizedBox.shrink());
    await api.events.close();
    await sl.reset();
  });
  test('save distinguishes definitive rejection and ambiguous transport',
      () async {
    for (final uncertain in [false, true]) {
      final client = await old.signedClient((r) async => old.response(
          r,
          uncertain
              ? {'message': 'bad gateway'}
              : {'code': '23514', 'message': 'invalid'},
          status: uncertain ? 502 : 400));
      final api = AdminSupabaseServiceImpl(client: client);
      final result = await api.addSong(CreateSongRequest(
          title: 'Bình yên',
          artist: 'Nghệ sĩ',
          duration: 120,
          releaseDate: DateTime.utc(2026),
          url: 'https://example.test/song.mp3'));
      expect(result.isLeft(), true);
      result.fold(
          (e) => expect(e.toString().contains('status unknown'), uncertain),
          (_) => fail('Unexpected save success'));
      await client.dispose();
    }
  });
  for (final size in [
    const Size(1920, 1080),
    const Size(1440, 900),
    const Size(1280, 720),
    const Size(1024, 768),
    const Size(768, 1024),
    const Size(390, 844),
    const Size(320, 640)
  ]) {
    for (final light in [false, true]) {
      testWidgets('Admin fixtures ${size.width} ${light ? 'light' : 'dark'}',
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
        sl.registerSingleton<CatalogRepository>(CatalogFake());
        final listening = history.MemoryListening();
        sl.registerSingleton<ListeningRepository>(listening);
        for (final section in [0, 1, 2, 3, 4, 5, 6, 7, 8]) {
          final key = GlobalKey();
          await tester.pumpWidget(MaterialApp(
              key: ValueKey(section),
              theme: light ? AppTheme.lightTheme : AppTheme.darkTheme,
              builder: (_, child) => RepaintBoundary(key: key, child: child!),
              home: AdminGate(child: AdminWorkspace(initialSection: section))));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await shot(tester, key,
              '$section-${size.width.toInt()}-${light ? 'light' : 'dark'}');
        }
        // Error, empty, loading use real state branches, not production fixtures.
        for (final state in ['error', 'empty', 'loading']) {
          api.fail = state == 'error';
          api.empty = state == 'empty';
          api.gate =
              state == 'loading' ? Completer<Map<String, dynamic>>() : null;
          final key = GlobalKey();
          await tester.pumpWidget(MaterialApp(
              key: ValueKey(state),
              theme: light ? AppTheme.lightTheme : AppTheme.darkTheme,
              builder: (_, child) => RepaintBoundary(key: key, child: child!),
              home: const AdminGate(child: AdminWorkspace())));
          if (state == 'loading') {
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 50));
          } else {
            await tester.pumpAndSettle();
          }
          await shot(tester, key,
              '$state-${size.width.toInt()}-${light ? 'light' : 'dark'}');
          expect(tester.takeException(), isNull);
          api.gate?.complete({'songs': 0, 'distribution': []});
          await tester.pumpAndSettle();
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await api.events.close();
        await listening.changes.close();
        await sl.reset();
        // Existing form, with catalog fields omitted in fixture to avoid real auth singleton.
        sl.registerSingleton<AdminWorkspaceService>(WorkspaceFake());
        final key = GlobalKey();
        await tester.pumpWidget(MaterialApp(
            theme: light ? AppTheme.lightTheme : AppTheme.darkTheme,
            builder: (_, child) => RepaintBoundary(key: key, child: child!),
            home: const AddEditSongPage()));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await shot(tester, key,
            'upload-${size.width.toInt()}-${light ? 'light' : 'dark'}');
        final formApi = sl<AdminWorkspaceService>() as WorkspaceFake;
        await tester.pumpWidget(const SizedBox.shrink());
        await formApi.events.close();
        await sl.reset();
      });
    }
  }
}
