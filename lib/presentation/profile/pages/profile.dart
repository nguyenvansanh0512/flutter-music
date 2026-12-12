import 'package:spotify/presentation/listening/listening_pages.dart';
import 'package:spotify/shared/widgets/music_ui.dart';
import 'package:spotify/presentation/catalog/music_catalog_views.dart';
import 'package:spotify/presentation/shell/application_frame.dart';
import 'package:spotify/presentation/auth/pages/signup_or_siginin.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:spotify/service_locator.dart';
import 'package:spotify/shared/bloc/favorites/favorites_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:spotify/presentation/profile/bloc/favorite_songs_cubit.dart';
import 'package:spotify/presentation/profile/bloc/favorite_songs_state.dart';
import 'package:spotify/presentation/profile/bloc/profile_info_cubit.dart';

import '../bloc/profile_info_state.dart';

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Your account'), actions: [
        MusicIconButton(
            label: 'My Listening Stats',
            icon: Icons.bar_chart,
            onPressed: () =>
                openListening(context, const ListeningStatsPage())),
        MusicIconButton(
            label: 'Settings',
            icon: Icons.tune,
            onPressed: () => navigateMusic('settings')),
        MusicIconButton(
            label: 'Log out',
            icon: Icons.logout,
            onPressed: () async {
              await Supabase.instance.client.auth.signOut();
              if (context.mounted) {
                Navigator.pushAndRemoveUntil(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const SignupOrSigninPage()),
                    (_) => false);
              }
            })
      ]),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _profileInfo(context),
          const SizedBox(
            height: 30,
          ),
          _favoriteSongs()
        ],
      ),
    );
  }

  Widget _profileInfo(BuildContext context) => BlocProvider(
      create: (_) => ProfileInfoCubit()..getUser(),
      child: BlocBuilder<ProfileInfoCubit, ProfileInfoState>(
          builder: (context, state) {
        if (state is ProfileInfoLoading) {
          return const Padding(
              padding: EdgeInsets.all(16), child: LoadingSkeleton(count: 1));
        }
        if (state is ProfileInfoFailure) {
          return const MusicEmptyState(
              title: 'Account unavailable', message: 'Please try again.');
        }
        if (state is! ProfileInfoLoaded) return const SizedBox.shrink();
        final user = state.userEntity;
        return Padding(
            padding: Ui.page(context),
            child: Row(children: [
              MusicArtwork(
                  url: user.imageURL,
                  size: MediaQuery.sizeOf(context).width < 600 ? 64 : 104,
                  circle: true,
                  icon: Icons.person_outline),
              const SizedBox(width: 20),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text('YOUR SPACE',
                        style: Theme.of(context).textTheme.labelSmall),
                    const SizedBox(height: 8),
                    Text(
                        user.fullName?.trim().isNotEmpty == true
                            ? user.fullName!
                            : 'User',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.headlineSmall),
                    const SizedBox(height: 8),
                    Text(user.email ?? '',
                        maxLines: 2, overflow: TextOverflow.ellipsis),
                    TextButton.icon(
                        onPressed: () => navigateMusic('library'),
                        icon:
                            const Icon(Icons.library_music_outlined, size: 18),
                        label: const Text('Your Library'))
                  ]))
            ]));
      }));

  Widget _favoriteSongs() {
    return Expanded(
        child: BlocProvider(
      create: (_) => FavoriteSongsCubit()..getFavoriteSongs(),
      child: Builder(
          builder: (context) => Column(children: [
                Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Padding(
                          padding: const EdgeInsets.only(left: 16),
                          child: Text('Liked Songs',
                              style: Theme.of(context).textTheme.titleLarge)),
                      IconButton(
                          tooltip: 'Refresh favorites',
                          icon: const Icon(Icons.refresh),
                          onPressed: () async {
                            await sl<FavoritesCubit>().refresh();
                            if (context.mounted) {
                              context
                                  .read<FavoriteSongsCubit>()
                                  .getFavoriteSongs();
                            }
                          }),
                    ]),
                Expanded(child:
                    BlocBuilder<FavoriteSongsCubit, FavoriteSongsState>(
                        builder: (context, state) {
                  if (state is FavoriteSongsLoading) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (state is FavoriteSongsFailure) {
                    return Center(
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(state.message),
                      TextButton(
                          onPressed: () async {
                            await sl<FavoritesCubit>().refresh();
                            if (context.mounted) {
                              context
                                  .read<FavoriteSongsCubit>()
                                  .getFavoriteSongs();
                            }
                          },
                          child: const Text('Retry')),
                    ]));
                  }
                  if (state is FavoriteSongsLoaded) {
                    return Column(children: [
                      if (state.warning != null) ...[
                        Text(state.warning!),
                        TextButton(
                            onPressed: () => context
                                .read<FavoriteSongsCubit>()
                                .getFavoriteSongs(),
                            child: const Text('Retry metadata')),
                      ],
                      Expanded(
                          child: state.favoriteSongs.isEmpty
                              ? const MusicEmptyState(
                                  title: 'Your favorites belong here',
                                  message:
                                      'Tap the heart on a song to save it to your collection.',
                                  icon: Icons.favorite_border)
                              : ListView.builder(
                                  itemCount: state.favoriteSongs.length,
                                  itemBuilder: (context, index) {
                                    final song = state.favoriteSongs[index];
                                    return MusicSongRow(
                                        key: ValueKey(song.identity.key),
                                        song: song,
                                        queue: state.favoriteSongs);
                                  },
                                )),
                      if (state.hasMore)
                        TextButton(
                            onPressed: state.loadingMore
                                ? null
                                : () => context
                                    .read<FavoriteSongsCubit>()
                                    .getFavoriteSongs(more: true),
                            child: Text(
                                state.loadingMore ? 'Loading…' : 'Load more')),
                    ]);
                  }
                  return const SizedBox.shrink();
                })),
              ])),
    ));
  }
}
