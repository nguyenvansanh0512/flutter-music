import 'dart:async';
import 'package:flutter/material.dart';
import 'package:spotify/presentation/jamendo/bloc/jamendo_cubit.dart';
import 'package:spotify/domain/usecases/get_jamendo_tracks_usecase.dart';
import 'package:spotify/presentation/catalog/catalog_pages.dart';
import 'package:spotify/presentation/library/library_cubit.dart';
import 'package:spotify/presentation/profile/pages/profile.dart';
import 'package:spotify/presentation/shell/application_frame.dart';
import 'package:spotify/shared/widgets/music_ui.dart';
import 'package:spotify/service_locator.dart';
import '../widgets/premium_home.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final catalog = JamendoCubit(sl<GetJamendoTracksUseCase>());
  @override
  void initState() {
    super.initState();
    markAppSurface('music');
    unawaited(catalog.load());
    if (sl.isRegistered<LibraryCubit>()) unawaited(sl<LibraryCubit>().load());
  }

  @override
  void dispose() {
    unawaited(catalog.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text('Home', style: Theme.of(context).textTheme.titleLarge),
          actions: [
            if (MediaQuery.sizeOf(context).width < 400)
              MusicIconButton(
                  label: 'Search music',
                  icon: Icons.search,
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          settings: const RouteSettings(name: 'search'),
                          builder: (_) => const UnifiedSearchPage())))
            else
              TextButton.icon(
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          settings: const RouteSettings(name: 'search'),
                          builder: (_) => const UnifiedSearchPage())),
                  icon: const Icon(Icons.search, size: 18),
                  label: const Text('Search music')),
            MusicIconButton(
                label: 'Settings',
                icon: Icons.tune_rounded,
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const MusicSettingsPage()))),
            MusicIconButton(
                label: 'Your account',
                icon: Icons.account_circle_outlined,
                onPressed: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const ProfilePage()))),
            const SizedBox(width: 12)
          ]),
      body: PremiumHomeBody(catalog: catalog));
}
