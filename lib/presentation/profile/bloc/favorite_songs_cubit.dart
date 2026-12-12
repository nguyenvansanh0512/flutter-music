import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:spotify/domain/usecases/get_favorite_songs_usecase.dart';
import 'package:spotify/shared/bloc/favorites/favorites_cubit.dart';
import 'package:spotify/service_locator.dart';
import 'favorite_songs_state.dart';

class FavoriteSongsCubit extends Cubit<FavoriteSongsState> {
  final GetFavoriteSongsUseCase loadPage;
  final FavoritesCubit favorites;
  late final StreamSubscription<FavoritesState> _changes;
  final Map<String, SongEntity> _known = {};
  int _offset = 0, _generation = 0;
  bool _hasMore = false, _loading = false;
  String? _warning;
  String? _userId;
  FavoriteSongsCubit(
      {GetFavoriteSongsUseCase? loadPage, FavoritesCubit? favorites})
      : loadPage = loadPage ?? sl<GetFavoriteSongsUseCase>(),
        favorites = favorites ?? sl<FavoritesCubit>(),
        super(FavoriteSongsLoading()) {
    _userId = this.favorites.repository.userId;
    _changes = this.favorites.stream.listen((state) {
      final currentUser = this.favorites.repository.userId;
      if (currentUser != _userId) {
        _userId = currentUser;
        ++_generation;
        _known.clear();
        _offset = 0;
        _hasMore = false;
        _loading = false;
        if (currentUser == null) {
          emit(FavoriteSongsFailure(message: 'Sign in to see favorites.'));
        } else {
          getFavoriteSongs();
        }
        return;
      }
      if (isClosed) return;
      if (!state.signedIn) {
        ++_generation;
        _known.clear();
        _loading = false;
        emit(FavoriteSongsFailure(message: 'Sign in to see favorites.'));
        return;
      }
      if (state.ready && !_loading) _publish();
    });
  }
  void _publish() {
    final keys = favorites.state;
    final songs = _known.values
        .where((song) => !keys.ready || keys.keys.contains(song.identity.key))
        .toList();
    emit(FavoriteSongsLoaded(
        favoriteSongs: songs,
        hasMore: _hasMore,
        loadingMore: _loading,
        warning: _warning));
  }

  Future<void> getFavoriteSongs({bool more = false}) async {
    if (_loading) return;
    final generation = ++_generation;
    final requestedUser = favorites.repository.userId;
    _loading = true;
    if (!more) {
      _known.clear();
      _offset = 0;
      emit(FavoriteSongsLoading());
    } else {
      _publish();
    }
    final result = await loadPage(params: _offset);
    if (isClosed ||
        generation != _generation ||
        requestedUser != favorites.repository.userId) {
      return;
    }
    _loading = false;
    result.fold((error) {
      if (more) {
        _warning = error;
        _publish();
      } else {
        emit(FavoriteSongsFailure(message: error));
      }
    }, (page) {
      for (final song in page.songs) {
        _known[song.identity.key] = song;
      }
      _offset += page.songs.length;
      _hasMore = page.hasMore;
      _warning = page.warning;
      _publish();
    });
  }

  @override
  Future<void> close() async {
    ++_generation;
    await _changes.cancel();
    return super.close();
  }
}
