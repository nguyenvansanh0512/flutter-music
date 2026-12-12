import 'dart:async';
import 'package:dartz/dartz.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:spotify/domain/entities/music_playlist.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:spotify/domain/repositories/playlist_repository.dart';
import 'package:spotify/domain/usecases/playlist_actions.dart';

class LibraryState {
  final String? owner, error, detailError;
  final List<MusicPlaylist> playlists;
  final PlaylistDetail? detail;
  final bool loading, loadingDetail, busy, hasMore;
  const LibraryState(
      {this.owner,
      this.error,
      this.detailError,
      this.playlists = const [],
      this.detail,
      this.loading = false,
      this.loadingDetail = false,
      this.busy = false,
      this.hasMore = false});
}

class LibraryCubit extends Cubit<LibraryState> {
  final PlaylistRepository repository;
  StreamSubscription<String?>? _auth;
  int _epoch = 0, _lists = 0, _details = 0;
  String search = '';
  LibrarySort sort = LibrarySort.updated;
  String? _detailId;
  LibraryCubit(this.repository)
      : super(LibraryState(owner: repository.userId)) {
    _auth = repository.userChanges.distinct().listen((owner) {
      if (owner == state.owner) return;
      ++_epoch;
      ++_lists;
      ++_details;
      search = '';
      sort = LibrarySort.updated;
      _detailId = null;
      emit(LibraryState(owner: owner));
    });
  }
  bool _valid(int epoch) =>
      !isClosed && epoch == _epoch && repository.userId == state.owner;
  void _emit(
      {List<MusicPlaylist>? playlists,
      PlaylistDetail? detail,
      bool clearDetail = false,
      bool? loading,
      bool? loadingDetail,
      bool? busy,
      bool? hasMore,
      String? error,
      String? detailError}) {
    if (isClosed) return;
    emit(LibraryState(
        owner: state.owner,
        playlists: playlists ?? state.playlists,
        detail: clearDetail ? null : detail ?? state.detail,
        loading: loading ?? state.loading,
        loadingDetail: loadingDetail ?? state.loadingDetail,
        busy: busy ?? state.busy,
        hasMore: hasMore ?? state.hasMore,
        error: error,
        detailError: detailError));
  }

  Future<void> load(
      {bool more = false, String? query, LibrarySort? order}) async {
    if (more && (state.loading || !state.hasMore)) return;
    if (query != null) search = query;
    if (order != null) sort = order;
    final epoch = _epoch, ticket = ++_lists;
    final old = more ? state.playlists : <MusicPlaylist>[];
    _emit(playlists: old, loading: true);
    final result =
        await repository.list(search: search, sort: sort, offset: old.length);
    if (!_valid(epoch) || ticket != _lists) return;
    result.fold(
        (e) => _emit(loading: false, error: e),
        (page) => _emit(
            playlists: [...old, ...page.playlists],
            loading: false,
            hasMore: page.hasMore));
  }

  Future<void> open(String id, {bool more = false}) async {
    if (more && (state.loadingDetail || state.detail?.hasMore != true)) return;
    final previous = more && _detailId == id ? state.detail : null;
    _detailId = id;
    final epoch = _epoch, ticket = ++_details;
    _emit(clearDetail: previous == null, loadingDetail: true);
    final result =
        await repository.detail(id, offset: previous?.items.length ?? 0);
    if (!_valid(epoch) || ticket != _details) return;
    result.fold((e) => _emit(loadingDetail: false, detailError: e), (value) {
      if (previous != null &&
          previous.playlist.revision != value.playlist.revision) {
        _emit(
            clearDetail: true,
            loadingDetail: false,
            detailError: 'Playlist changed. Refresh before continuing.');
      } else {
        _emit(
            loadingDetail: false,
            detail: PlaylistDetail(
                value.playlist, [...?previous?.items, ...value.items],
                hasMore: value.hasMore,
                warning: value.warning ?? previous?.warning));
      }
    });
  }

  Future<Either<String, T>> _write<T>(
      Future<Either<String, T>> Function() action,
      {String? refreshId,
      bool deleted = false}) async {
    if (state.owner == null || repository.userId != state.owner) {
      return const Left('Session changed. Sign in and reopen Your Library.');
    }
    if (state.busy) {
      return const Left('A playlist update is already in progress.');
    }
    final epoch = _epoch;
    _emit(busy: true);
    Either<String, T> result;
    try {
      result = await action();
    } catch (_) {
      result = const Left('Could not save playlist. Retry.');
    }
    if (!_valid(epoch)) {
      return const Left('Session changed. Reopen Your Library.');
    }
    if (result.isRight()) {
      if (deleted && _detailId == refreshId) {
        ++_details;
        _detailId = null;
        _emit(clearDetail: true);
      }
      await load();
      if (!_valid(epoch)) {
        return const Left('Session changed. Reopen Your Library.');
      }
      if (!deleted && refreshId == _detailId && refreshId != null) {
        await open(refreshId);
      }
    }
    if (_valid(epoch)) {
      _emit(busy: false, error: state.error, detailError: state.detailError);
    }
    return result;
  }

  Future<Either<String, MusicPlaylist>> create(
          String name, String description) =>
      _write(() => PlaylistActions(repository).create(name, description));
  Future<Either<String, bool>> update(
          String id, String name, String description) =>
      _write(() => PlaylistActions(repository).update(id, name, description),
          refreshId: id);
  Future<Either<String, bool>> delete(String id) =>
      _write(() => repository.delete(id), refreshId: id, deleted: true);
  Future<Either<String, bool>> add(String id, SongIdentity song) =>
      _write(() => repository.add(id, song), refreshId: id);
  Future<Either<String, bool>> remove(String id, String item) =>
      _write(() => repository.remove(id, item), refreshId: id);
  Future<Either<String, bool>> reorder(
          String id, List<String> items, int revision) =>
      _write(() => repository.reorder(id, items, revision), refreshId: id);
  @override
  Future<void> close() async {
    ++_epoch;
    await _auth?.cancel();
    return super.close();
  }
}
