import 'dart:async';
import 'package:dartz/dartz.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:spotify/domain/entities/song_identity.dart';
import 'package:spotify/domain/repositories/favorites_repository.dart';

class FavoritesState {
  final Set<String> keys;
  final Set<String> pending;
  final bool ready;
  final bool signedIn;
  final String? error;
  final int revision;
  FavoritesState(
      {Set<String> keys = const {},
      Set<String> pending = const {},
      this.ready = false,
      this.signedIn = false,
      this.error,
      this.revision = 0})
      : keys = Set.unmodifiable(keys),
        pending = Set.unmodifiable(pending);
}

class FavoritesCubit extends Cubit<FavoritesState> {
  final FavoritesRepository repository;
  StreamSubscription<String?>? _auth;
  String? _user;
  int _generation = 0;
  FavoritesCubit(this.repository, {bool observeAuth = true})
      : super(FavoritesState()) {
    if (observeAuth) {
      _auth = repository.userChanges.listen((user) {
        if (user != _user) refresh();
      });
      refresh();
    }
  }
  Future<void> refresh() async {
    if (isClosed) return;
    final user = repository.userId;
    if (user == _user && state.pending.isNotEmpty) return;
    _user = user;
    final generation = ++_generation;
    emit(FavoritesState(signedIn: user != null, revision: state.revision + 1));
    if (user == null) {
      emit(FavoritesState(ready: true, revision: state.revision));
      return;
    }
    final result = await repository.getKeys();
    if (isClosed || generation != _generation || repository.userId != user) {
      return;
    }
    result.fold(
      (error) => emit(FavoritesState(
          signedIn: true, error: error, revision: state.revision)),
      (keys) => emit(FavoritesState(
          signedIn: true, ready: true, keys: keys, revision: state.revision)),
    );
  }

  Future<Either<String, bool>> toggle(SongIdentity identity) async {
    if (!state.signedIn || repository.userId == null) {
      return const Left('Sign in to use favorites.');
    }
    if (!state.ready) {
      return Left(state.error ?? 'Favorites are still loading.');
    }
    if (state.pending.contains(identity.key)) {
      return const Left('Favorite update already in progress.');
    }
    if (!identity.isValid) return const Left('Invalid song identity.');
    final before = state.keys.contains(identity.key), desired = !before;
    final generation = _generation, user = repository.userId;
    final keys = {...state.keys};
    if (desired) {
      keys.add(identity.key);
    } else {
      keys.remove(identity.key);
    }
    emit(FavoritesState(
        keys: keys,
        pending: {...state.pending, identity.key},
        ready: true,
        signedIn: true,
        revision: state.revision));
    Either<String, bool> result;
    try {
      result = await repository.setFavorite(identity, desired);
    } catch (_) {
      result = const Left('Could not save favorite. Please retry.');
    }
    if (isClosed || generation != _generation || user != repository.userId) {
      return result;
    }
    final next = {...state.keys},
        pending = {...state.pending}..remove(identity.key);
    result.fold((error) {
      if (before) {
        next.add(identity.key);
      } else {
        next.remove(identity.key);
      }
      emit(FavoritesState(
          keys: next,
          pending: pending,
          ready: true,
          signedIn: true,
          error: error,
          revision: state.revision));
    }, (_) {
      emit(FavoritesState(
          keys: next,
          pending: pending,
          ready: true,
          signedIn: true,
          revision: state.revision + 1));
    });
    return result;
  }

  @override
  Future<void> close() async {
    ++_generation;
    await _auth?.cancel();
    return super.close();
  }
}
