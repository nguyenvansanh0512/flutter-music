import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:spotify/shared/bloc/favorite_button/favorite_button_state.dart';
import 'package:spotify/domain/usecases/add_or_remove_favorite_song_usecase.dart';
import 'package:spotify/service_locator.dart';

class FavoriteButtonCubit extends Cubit<FavoriteButtonState> {
  FavoriteButtonCubit() : super(FavoriteButtonInitial());

  bool _pending = false;

  Future<bool> favoriteButtonUpdated(String songId) async {
    if (_pending || isClosed) return false;
    _pending = true;
    var result =
        await sl<AddOrRemoveFavoriteSongUseCase>().call(params: songId);
    _pending = false;
    if (isClosed) return false;
    return result.fold(
      (l) => false,
      (isFavorite) {
        emit(FavoriteButtonUpdated(isFavorite: isFavorite));
        return true;
      },
    );
  }
}
