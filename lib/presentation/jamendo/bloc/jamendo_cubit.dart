import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:spotify/domain/usecases/get_jamendo_tracks_usecase.dart';
import 'jamendo_state.dart';

class JamendoCubit extends Cubit<JamendoState> {
  final GetJamendoTracksUseCase getTracks;
  int _requestId = 0;
  String _query = '';
  bool _loading = false;
  int _offset = 0;
  JamendoCubit(this.getTracks) : super(JamendoLoading());

  // Search on submit, not every keystroke, to keep experimental API usage small.
  Future<void> load({String query = ''}) async {
    if (_loading && _query == query.trim()) return;
    _loading = true;
    _query = query.trim();
    final requestId = ++_requestId;
    emit(JamendoLoading());
    final result = await getTracks(query: _query);
    if (isClosed || requestId != _requestId) return;
    _loading = false;
    _offset = 20;
    result.fold((error) => emit(JamendoError(error)),
        (tracks) => emit(JamendoLoaded(tracks, hasMore: tracks.length == 20)));
  }

  Future<void> more() async {
    final before = state;
    if (_loading || before is! JamendoLoaded || !before.hasMore) return;
    _loading = true;
    final requestId = ++_requestId;
    emit(JamendoLoaded(before.tracks, hasMore: true, loadingMore: true));
    final result = await getTracks(query: _query, offset: _offset);
    if (isClosed || requestId != _requestId) return;
    _loading = false;
    result.fold(
        (error) =>
            emit(JamendoLoaded(before.tracks, hasMore: true, warning: error)),
        (tracks) {
      _offset += 20;
      final merged = {
        for (final song in [...before.tracks, ...tracks])
          song.identity.key: song
      };
      emit(JamendoLoaded(merged.values.toList(),
          hasMore: tracks.length == 20 && _offset <= 1000));
    });
  }

  Future<void> retry() => load(query: _query);
}
