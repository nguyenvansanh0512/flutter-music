import 'package:spotify/data/services/admin_workspace_service.dart';
import 'package:spotify/domain/listening/listening.dart';
import 'package:spotify/domain/listening/listening_tracker.dart';
import 'package:spotify/data/repositories/listening_repository_impl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spotify/domain/usecases/admin/discard_pending_uploads_usecase.dart';
import 'package:spotify/data/repositories/favorites_repository_impl.dart';
import 'package:spotify/domain/repositories/favorites_repository.dart';
import 'package:spotify/shared/bloc/favorites/favorites_cubit.dart';
import 'package:spotify/data/services/jamendo_api_service.dart';
import 'package:spotify/data/repositories/jamendo_repository_impl.dart';
import 'package:spotify/domain/repositories/jamendo_repository.dart';
import 'package:spotify/domain/usecases/get_jamendo_tracks_usecase.dart';
import 'package:get_it/get_it.dart';
import 'package:spotify/domain/repositories/catalog_repository.dart';
import 'package:spotify/data/repositories/catalog_repository_impl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:spotify/domain/repositories/playlist_repository.dart';
import 'package:spotify/data/repositories/playlist_repository_impl.dart';
import 'package:spotify/presentation/library/library_cubit.dart';
import 'package:dartz/dartz.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:spotify/presentation/song_player/bloc/song_player_cubit.dart';
import 'package:spotify/data/repositories/auth_repository_impl.dart';
import 'package:spotify/data/repositories/admin_repository_impl.dart';
import 'package:spotify/data/services/auth_supabase_service.dart';
import 'package:spotify/data/services/admin_supabase_service.dart';
import 'package:spotify/domain/repositories/auth_repository.dart';
import 'package:spotify/domain/repositories/admin_repository.dart';
import 'package:spotify/domain/usecases/get_user_usecase.dart';
import 'package:spotify/domain/usecases/signup_usecase.dart';
import 'package:spotify/domain/usecases/add_or_remove_favorite_song_usecase.dart';
import 'package:spotify/domain/usecases/get_favorite_songs_usecase.dart';
import 'package:spotify/domain/usecases/get_news_songs_usecase.dart';
import 'package:spotify/domain/usecases/get_playlist_usecase.dart';
import 'package:spotify/domain/usecases/is_favorite_song_usecase.dart';
import 'package:spotify/domain/usecases/search_songs_usecase.dart';
import 'package:spotify/domain/usecases/admin/add_song_usecase.dart';
import 'package:spotify/domain/usecases/admin/update_song_usecase.dart';
import 'package:spotify/domain/usecases/admin/delete_song_usecase.dart';
import 'package:spotify/domain/usecases/admin/get_all_songs_admin_usecase.dart';
import 'package:spotify/domain/usecases/admin/check_admin_usecase.dart';
import 'package:spotify/domain/usecases/admin/upload_song_file_usecase.dart';
import 'package:spotify/domain/usecases/admin/upload_cover_image_usecase.dart';
import 'package:spotify/domain/usecases/admin/upload_lyrics_file_usecase.dart';

import 'data/repositories/song_repository_impl.dart';
import 'data/services/song_supabase_service.dart';
import 'domain/repositories/song_repository.dart';
import 'domain/usecases/signin_usecase.dart';

final sl = GetIt.instance;

Future<void> initializeDependencies() async {
  sl.registerLazySingleton<AdminWorkspaceService>(
      () => AdminWorkspaceServiceImpl(Supabase.instance.client));
  sl.registerLazySingleton<JamendoApiService>(() => JamendoApiService(),
      dispose: (service) => service.close());
  sl.registerLazySingleton<JamendoRepository>(
      () => JamendoRepositoryImpl(sl<JamendoApiService>()));
  sl.registerLazySingleton<CatalogRepository>(() => CatalogRepositoryImpl(
      client: Supabase.instance.client, jamendo: sl<JamendoApiService>()));
  sl.registerLazySingleton<GetJamendoTracksUseCase>(
      () => GetJamendoTracksUseCase(sl<JamendoRepository>()));
  sl.registerLazySingleton<FavoritesRepository>(
      () => FavoritesRepositoryImpl(jamendo: sl<JamendoApiService>()));
  sl.registerLazySingleton<PlaylistRepository>(() => PlaylistRepositoryImpl(
      client: Supabase.instance.client, jamendo: sl<JamendoApiService>()));
  sl.registerLazySingleton<LibraryCubit>(
      () => LibraryCubit(sl<PlaylistRepository>()),
      dispose: (library) => library.close());
  sl.registerSingleton<FavoritesCubit>(
      FavoritesCubit(sl<FavoritesRepository>()),
      dispose: (store) => store.close());
  sl.registerLazySingleton<ListeningRepository>(() => ListeningRepositoryImpl(
      Supabase.instance.client, sl<JamendoApiService>()));
  final historyPreferences = await SharedPreferences.getInstance();
  sl.registerSingleton<ListeningTracker>(
      ListeningTracker(sl<ListeningRepository>(),
          enabled: historyPreferences.getBool('listening_history_opt_in_v1') ??
              false),
      dispose: (tracker) => tracker.close());
  sl.registerSingleton<SongPlayerCubit>(
      SongPlayerCubit(
        tracker: sl<ListeningTracker>(),
        userId: () => sl<FavoritesRepository>().userId,
        userChanges: sl<FavoritesRepository>().userChanges,
        resolve: (song) async {
          if (song.source == SongSource.supabase) return Right(song);
          final result =
              await sl<JamendoApiService>().getByIds([song.sourceId]);
          return result.fold(
              (error) => Left(error),
              (songs) => songs.isEmpty || songs.first.url.isEmpty
                  ? const Left('This Jamendo track is no longer available.')
                  : Right(songs.first));
        },
      ),
      dispose: (player) => player.close());
  sl.registerSingleton<AuthSupabaseService>(AuthSupabaseServiceImpl());

  sl.registerSingleton<SongSupabaseService>(
      SongSupabaseServiceImpl(favorites: sl<FavoritesRepository>()));

  sl.registerSingleton<AuthRepository>(AuthRepositoryImpl());

  sl.registerSingleton<SongsRepository>(SongRepositoryImpl());

  sl.registerSingleton<SignupUseCase>(SignupUseCase());

  sl.registerSingleton<SigninUseCase>(SigninUseCase());

  sl.registerSingleton<GetNewsSongsUseCase>(GetNewsSongsUseCase());

  sl.registerSingleton<GetPlayListUseCase>(GetPlayListUseCase());

  sl.registerSingleton<AddOrRemoveFavoriteSongUseCase>(
      AddOrRemoveFavoriteSongUseCase());

  sl.registerSingleton<IsFavoriteSongUseCase>(IsFavoriteSongUseCase());

  sl.registerSingleton<GetUserUseCase>(GetUserUseCase());

  sl.registerSingleton<GetFavoriteSongsUseCase>(GetFavoriteSongsUseCase());

  sl.registerSingleton<SearchSongsUseCase>(SearchSongsUseCase());

  sl.registerSingleton<DiscardPendingUploadsUseCase>(
      DiscardPendingUploadsUseCase());
  // Admin dependencies
  sl.registerSingleton<AdminSupabaseService>(AdminSupabaseServiceImpl());

  sl.registerSingleton<AdminRepository>(AdminRepositoryImpl());

  sl.registerSingleton<GetAllSongsAdminUseCase>(GetAllSongsAdminUseCase());

  sl.registerSingleton<AddSongUseCase>(AddSongUseCase());

  sl.registerSingleton<UpdateSongUseCase>(UpdateSongUseCase());

  sl.registerSingleton<DeleteSongUseCase>(DeleteSongUseCase());

  sl.registerSingleton<CheckAdminUseCase>(CheckAdminUseCase());

  sl.registerSingleton<UploadSongFileUseCase>(UploadSongFileUseCase());

  sl.registerSingleton<UploadCoverImageUseCase>(UploadCoverImageUseCase());

  sl.registerSingleton<UploadLyricsFileUseCase>(UploadLyricsFileUseCase());
}
