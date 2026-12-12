import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:spotify/domain/entities/catalog.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:spotify/domain/repositories/catalog_repository.dart';

class CatalogState {
  final CatalogPage page;
  final bool loading;
  final String? error;
  const CatalogState(
      {this.page = const CatalogPage(), this.loading = false, this.error});
}

class CatalogCubit extends Cubit<CatalogState> {
  final CatalogRepository repository;
  CatalogQuery query;
  int _generation = 0;
  StreamSubscription<String?>? _auth;
  String? _owner;
  CatalogCubit(this.repository, this.query,
      {Stream<String?>? userChanges, String? initialUser})
      : super(const CatalogState()) {
    _owner = initialUser;
    _auth = userChanges?.distinct().listen((user) {
      if (user == _owner) return;
      _owner = user;
      ++_generation;
      if (!isClosed) emit(const CatalogState());
    });
  }
  Future<void> load({bool more = false}) async {
    if (isClosed || state.loading && more || more && !state.page.hasMore) {
      return;
    }
    final generation = ++_generation;
    final previous = more ? state.page : const CatalogPage();
    emit(CatalogState(page: previous, loading: true));
    final result = await repository
        .load(query.page(previous.songs.length + previous.entries.length));
    if (isClosed || generation != _generation) return;
    result.fold(
        (error) => emit(CatalogState(page: previous, error: error)),
        (page) => emit(CatalogState(
            page: CatalogPage(
                songs: [...previous.songs, ...page.songs],
                entries: [...previous.entries, ...page.entries],
                hasMore: page.hasMore))));
  }

  @override
  Future<void> close() async {
    ++_generation;
    await _auth?.cancel();
    return super.close();
  }
}

class SearchGroup {
  final SongSource source;
  final CatalogKind kind;
  const SearchGroup(this.source, this.kind);
  String get key => '${source.name}:${kind.name}';
}

class UnifiedSearchState {
  final Map<String, CatalogState> groups;
  const UnifiedSearchState([this.groups = const {}]);
}

class UnifiedSearchCubit extends Cubit<UnifiedSearchState> {
  final CatalogRepository repository;
  String term = '';
  CatalogKind? filter;
  int _generation = 0;
  final _pages = <String, int>{};
  StreamSubscription<String?>? _auth;
  String? _owner;
  UnifiedSearchCubit(this.repository,
      {Stream<String?>? userChanges, String? initialUser})
      : super(const UnifiedSearchState()) {
    _owner = initialUser;
    _auth = userChanges?.distinct().listen((user) {
      if (user == _owner) return;
      _owner = user;
      ++_generation;
      _pages.clear();
      term = '';
      if (!isClosed) emit(const UnifiedSearchState());
    });
  }
  List<SearchGroup> get groups => [
        for (final source in SongSource.values)
          for (final kind in filter == null
              ? [CatalogKind.songs, CatalogKind.artists, CatalogKind.albums]
              : [filter!])
            SearchGroup(source, kind)
      ];
  Future<void> submit(String value, {CatalogKind? kind}) async {
    term = value.trim();
    filter = kind;
    final generation = ++_generation;
    _pages.clear();
    emit(const UnifiedSearchState());
    if (term.isEmpty) return;
    await Future.wait(groups.map((group) => _load(group, generation)));
  }

  Future<void> more(SearchGroup group) => _load(group, _generation, more: true);
  Future<void> retry(SearchGroup group) => _load(group, _generation);
  Future<void> _load(SearchGroup group, int generation,
      {bool more = false}) async {
    final key = group.key;
    final old = state.groups[key] ?? const CatalogState();
    if (more && (old.loading || !old.page.hasMore)) return;
    final ticket = (_pages[key] ?? 0) + 1;
    _pages[key] = ticket;
    final previous = more ? old.page : const CatalogPage();
    emit(UnifiedSearchState(
        {...state.groups, key: CatalogState(page: previous, loading: true)}));
    final result = await repository.load(CatalogQuery(
        source: group.source,
        kind: group.kind,
        term: term,
        offset: previous.songs.length + previous.entries.length));
    if (isClosed || generation != _generation || _pages[key] != ticket) return;
    result.fold(
        (e) => emit(UnifiedSearchState(
            {...state.groups, key: CatalogState(page: previous, error: e)})),
        (page) => emit(UnifiedSearchState({
              ...state.groups,
              key: CatalogState(
                  page: CatalogPage(
                      songs: [...previous.songs, ...page.songs],
                      entries: [...previous.entries, ...page.entries],
                      hasMore: page.hasMore))
            })));
  }

  @override
  Future<void> close() async {
    ++_generation;
    await _auth?.cancel();
    return super.close();
  }
}
