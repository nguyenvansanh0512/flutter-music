import 'package:spotify/presentation/listening/listening_pages.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:spotify/presentation/home/pages/home.dart';
import 'package:spotify/presentation/catalog/catalog_pages.dart';
import 'package:spotify/presentation/library/library_pages.dart';
import 'package:spotify/presentation/library/library_cubit.dart';
import 'package:spotify/presentation/profile/pages/profile.dart';
import 'package:spotify/presentation/admin/pages/admin_dashboard.dart';
import 'package:spotify/presentation/catalog/catalog_admin.dart';
import 'package:spotify/presentation/choose_mode/bloc/theme_cubit.dart';
import 'package:spotify/domain/repositories/favorites_repository.dart';
import 'package:spotify/shared/widgets/music_ui.dart';
import 'package:spotify/presentation/ai/ai_chorus_reels_page.dart';
import 'package:spotify/presentation/ai/ai_dj_widgets.dart';
import 'package:spotify/service_locator.dart';
import '../song_player/widgets/playback_ui.dart';

final frameSurface = ValueNotifier<String>('auth');
final frameSelection = ValueNotifier<String>('home');
void markAppSurface(String value) {
  scheduleMicrotask(() {
    frameSurface.value = value;
    if (value == 'admin') frameSelection.value = 'admin';
  });
}

class FrameRouteObserver extends NavigatorObserver {
  void _update(Route<dynamic>? route) {
    final name = route?.settings.name;
    if (name != null &&
        [
          'home',
          'explore',
          'search',
          'library',
          'profile',
          'settings',
          'admin',
          'catalog',
          'reels'
        ].contains(name)) {
      scheduleMicrotask(() => frameSelection.value = name);
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _update(route);
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _update(previousRoute);
}

final frameRouteObserver = FrameRouteObserver();
void navigateMusic(String destination) {
  final nav = playbackNavigatorKey.currentState;
  if (nav == null) return;
  if (destination == 'home') {
    nav.popUntil((r) => r.isFirst);
    frameSelection.value = 'home';
    return;
  }
  if (frameSelection.value == destination && destination != 'profile') return;
  final Widget page = switch (destination) {
    'explore' => const BrowsePage(),
    'search' => const UnifiedSearchPage(),
    'library' => const YourLibraryPage(),
    'profile' => const ProfilePage(),
    'settings' => const MusicSettingsPage(),
    'admin' => const AdminDashboardPage(),
    'catalog' => const CatalogAdminPage(),
    'reels' => const AiChorusReelsPage(),
    _ => const HomePage()
  };
  nav.push(MaterialPageRoute(
      settings: RouteSettings(name: destination), builder: (_) => page));
}

class ApplicationFrame extends StatefulWidget {
  final Widget child, player;
  final bool fullPlayer;
  final bool? enabled;
  const ApplicationFrame(
      {super.key,
      required this.child,
      required this.player,
      this.fullPlayer = false,
      this.enabled});
  @override
  State<ApplicationFrame> createState() => _ApplicationFrameState();
}

class _ApplicationFrameState extends State<ApplicationFrame> {
  StreamSubscription<String?>? auth;
  @override
  void initState() {
    super.initState();
    if (sl.isRegistered<FavoritesRepository>()) {
      auth = sl<FavoritesRepository>().userChanges.listen((user) {
        if (user == null) markAppSurface('auth');
      });
    }
  }

  @override
  void dispose() {
    unawaited(auth?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
      valueListenable: frameSurface,
      builder: (context, surface, _) {
        if (surface == 'admin') return widget.child;
        final enabled = widget.enabled ?? surface != 'auth';
        final width = MediaQuery.sizeOf(context).width;
        final compact = width < 600, rail = width < 1024;
        final admin = surface == 'admin';
        final destinations = admin
            ? ['admin', 'catalog', 'search', 'library']
            : ['home', 'explore', 'search', 'library'];
        return Material(
            color: Theme.of(context).scaffoldBackgroundColor,
            child: Column(children: [
              Expanded(
                  child: Row(children: [
                if (enabled && !compact && !widget.fullPlayer)
                  _MusicSidebar(rail: rail, admin: surface == 'admin'),
                Expanded(child: widget.child)
              ])),
              if (enabled && !widget.fullPlayer) const AiRadioDjBanner(),
              if (enabled && !widget.fullPlayer) widget.player,
              if (enabled &&
                  compact &&
                  !widget.fullPlayer &&
                  MediaQuery.viewInsetsOf(context).bottom == 0)
                ValueListenableBuilder<String>(
                    valueListenable: frameSelection,
                    builder: (context, selected, _) => NavigationBar(
                            selectedIndex:
                                destinations.indexOf(selected).clamp(0, 3),
                            onDestinationSelected: (i) =>
                                navigateMusic(destinations[i]),
                            destinations: [
                              NavigationDestination(
                                  icon: Icon(admin
                                      ? Icons.music_note_outlined
                                      : Icons.home_outlined),
                                  selectedIcon: Icon(admin
                                      ? Icons.music_note
                                      : Icons.home_rounded),
                                  label: admin ? 'Songs' : 'Home'),
                              NavigationDestination(
                                  icon: Icon(admin
                                      ? Icons.category_outlined
                                      : Icons.explore_outlined),
                                  selectedIcon: Icon(admin
                                      ? Icons.category
                                      : Icons.explore_rounded),
                                  label: admin ? 'Catalog' : 'Explore'),
                              NavigationDestination(
                                  icon: Icon(Icons.search), label: 'Search'),
                              NavigationDestination(
                                  icon: Icon(Icons.library_music_outlined),
                                  selectedIcon: Icon(Icons.library_music),
                                  label: 'Library')
                            ]))
            ]));
      });
}

class _MusicSidebar extends StatelessWidget {
  final bool rail, admin;
  const _MusicSidebar({required this.rail, required this.admin});
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Container(
        width: rail ? 88 : 240,
        decoration: BoxDecoration(
            color: c.surface,
            border: Border(
                right:
                    BorderSide(color: c.outlineVariant.withValues(alpha: .5)))),
        child: SafeArea(
            bottom: false,
            child: Padding(
                padding: EdgeInsets.symmetric(
                    horizontal: rail ? 12 : 20, vertical: 20),
                child: Column(children: [
                  Expanded(
                      child: ListView(padding: EdgeInsets.zero, children: [
                    Padding(
                        padding:
                            EdgeInsets.only(left: rail ? 14 : 8, bottom: 16),
                        child: MusicWordmark(compact: rail)),
                    if (!rail)
                      Padding(
                          padding: const EdgeInsets.only(left: 12, bottom: 12),
                          child: Text(admin ? 'WORKSPACE' : 'DISCOVER',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(
                                      letterSpacing: 1.8,
                                      color: c.onSurfaceVariant))),
                    if (admin) ...[
                      _nav(context, 'admin', 'Manage songs',
                          Icons.music_note_outlined),
                      _nav(context, 'catalog', 'Local catalog',
                          Icons.category_outlined)
                    ] else ...[
                      _nav(context, 'home', 'Home', Icons.home_outlined),
                      _nav(context, 'explore', 'Explore',
                          Icons.explore_outlined),
                      _nav(context, 'reels', 'AI Chorus Reels',
                          Icons.auto_awesome_outlined),
                      _nav(context, 'search', 'Search', Icons.search),
                      _nav(context, 'library', 'Your Library',
                          Icons.library_music_outlined)
                    ],
                    const SizedBox(height: 8),
                    _nav(context, 'profile', 'Liked Songs',
                        Icons.favorite_border),
                    if (!rail && sl.isRegistered<LibraryCubit>()) ...[
                      const SizedBox(height: 12),
                      Row(children: [
                        Expanded(
                            child: Text('YOUR PLAYLISTS',
                                style: Theme.of(context)
                                    .textTheme
                                    .labelSmall
                                    ?.copyWith(
                                        letterSpacing: 1.4,
                                        color: c.onSurfaceVariant))),
                        MusicIconButton(
                            label: 'Create playlist',
                            icon: Icons.add,
                            onPressed: () {
                              final root = playbackNavigatorKey
                                  .currentState?.overlay?.context;
                              if (root != null) {
                                editPlaylist(root, sl<LibraryCubit>());
                              }
                            })
                      ]),
                      BlocBuilder<LibraryCubit, LibraryState>(
                          bloc: sl<LibraryCubit>(),
                          builder: (context, state) => Column(children: [
                                for (final playlist in state.playlists)
                                  Padding(
                                      padding: const EdgeInsets.only(bottom: 4),
                                      child: HoverSurface(
                                          onTap: () => playbackNavigatorKey
                                              .currentState
                                              ?.push(MaterialPageRoute(
                                                  builder: (_) =>
                                                      PlaylistDetailPage(
                                                          id: playlist.id))),
                                          child: Row(children: [
                                            const Icon(Icons.queue_music,
                                                size: 18),
                                            const SizedBox(width: 12),
                                            Expanded(
                                                child: Text(playlist.name,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: Theme.of(context)
                                                        .textTheme
                                                        .bodySmall))
                                          ]))),
                                if (state.playlists.isEmpty)
                                  Padding(
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 12, horizontal: 12),
                                      child: Text(
                                          'A space for your favorite sounds.',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall))
                              ])),
                    ],
                  ])),
                  const Divider(),
                  const SizedBox(height: 8),
                  _nav(context, 'settings', 'Settings', Icons.tune_rounded),
                  _nav(context, 'profile', 'Your account',
                      Icons.account_circle_outlined)
                ]))));
  }

  Widget _nav(BuildContext context, String destination, String label,
          IconData icon) =>
      ValueListenableBuilder<String>(
          valueListenable: frameSelection,
          builder: (context, selected, _) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Semantics(
                  label: label,
                  button: true,
                  selected: selected == destination,
                  child: HoverSurface(
                      selected: selected == destination,
                      onTap: () => navigateMusic(destination),
                      padding: EdgeInsets.symmetric(
                          horizontal: rail ? 10 : 12, vertical: 14),
                      child: Row(
                          mainAxisAlignment: rail
                              ? MainAxisAlignment.center
                              : MainAxisAlignment.start,
                          children: [
                            Icon(icon,
                                color: selected == destination
                                    ? Theme.of(context).colorScheme.primary
                                    : null,
                                size: 22),
                            if (!rail) ...[
                              const SizedBox(width: 14),
                              Expanded(
                                  child: Text(label,
                                      style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: selected == destination
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                          color: selected == destination
                                              ? Theme.of(context)
                                                  .colorScheme
                                                  .onSurface
                                              : Theme.of(context)
                                                  .colorScheme
                                                  .onSurfaceVariant)))
                            ],
                          ])))));
}

class MusicSettingsPage extends StatelessWidget {
  const MusicSettingsPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(padding: Ui.page(context), children: [
        Text('Make yourself at home.',
            style: Theme.of(context).textTheme.headlineLarge),
        const SizedBox(height: 8),
        Text('Personalize the way your music looks.',
            style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 24),
        const HistoryPrivacyControl(),
        const SizedBox(height: 32),
        BlocBuilder<ThemeCubit, ThemeMode>(
            builder: (context, mode) => HoverSurface(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text('Appearance',
                          style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 16),
                      Wrap(spacing: 12, children: [
                        for (final value in ThemeMode.values)
                          ChoiceChip(
                              label: Text(value.name),
                              selected: mode == value,
                              onSelected: (_) =>
                                  context.read<ThemeCubit>().updateTheme(value))
                      ])
                    ]))),
      ]));
}
