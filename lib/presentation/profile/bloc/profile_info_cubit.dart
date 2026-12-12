import 'package:flutter_bloc/flutter_bloc.dart';
import 'dart:async';
import 'package:spotify/domain/repositories/favorites_repository.dart';
import 'package:spotify/domain/usecases/get_user_usecase.dart';
import 'package:spotify/presentation/profile/bloc/profile_info_state.dart';
import 'package:spotify/service_locator.dart';

class ProfileInfoCubit extends Cubit<ProfileInfoState> {
  final String? Function()? userId;
  final GetUserUseCase? useCase;
  StreamSubscription<String?>? _auth;
  int _generation = 0;
  String? _owner;
  ProfileInfoCubit(
      {String? Function()? userId, Stream<String?>? changes, this.useCase})
      : userId = userId ??
            (sl.isRegistered<FavoritesRepository>()
                ? () => sl<FavoritesRepository>().userId
                : null),
        super(ProfileInfoLoading()) {
    _owner = this.userId?.call();
    _auth = (changes ??
            (sl.isRegistered<FavoritesRepository>()
                ? sl<FavoritesRepository>().userChanges
                : null))
        ?.distinct()
        .listen((owner) {
      if (owner == _owner || isClosed) return;
      _owner = owner;
      ++_generation;
      emit(ProfileInfoFailure());
      if (owner != null) unawaited(getUser());
    });
  }

  Future<void> getUser() async {
    final ticket = ++_generation, owner = userId?.call();
    if (userId != null && owner == null) {
      if (!isClosed) emit(ProfileInfoFailure());
      return;
    }
    if (isClosed) return;
    emit(ProfileInfoLoading());
    var user = await (useCase ?? sl<GetUserUseCase>()).call();

    if (isClosed ||
        ticket != _generation ||
        (userId != null && owner != userId!())) {
      return;
    }
    user.fold((l) {
      emit(ProfileInfoFailure());
    }, (userEntity) {
      emit(ProfileInfoLoaded(userEntity: userEntity));
    });
  }

  @override
  Future<void> close() async {
    ++_generation;
    await _auth?.cancel();
    return super.close();
  }
}
