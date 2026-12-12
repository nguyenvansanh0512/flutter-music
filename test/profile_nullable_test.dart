import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotify/domain/entities/user_entity.dart';
import 'package:spotify/domain/usecases/get_user_usecase.dart';
import 'package:spotify/domain/usecases/get_favorite_songs_usecase.dart';
import 'package:spotify/presentation/profile/pages/profile.dart';
import 'package:spotify/service_locator.dart';
import 'package:spotify/shared/bloc/favorites/favorites_cubit.dart';
import 'multi_source_favorites_test.dart' show MemoryFavorites;

class NullableProfile extends GetUserUseCase {
  @override
  Future<Either> call({params}) async => Right(UserEntity());
}

void main() {
  testWidgets(
      'Profile accepts nullable account metadata without hiding Favorites',
      (tester) async {
    await sl.reset();
    final repo = MemoryFavorites();
    final store = FavoritesCubit(repo, observeAuth: false);
    sl.registerSingleton<GetUserUseCase>(NullableProfile());
    sl.registerSingleton<GetFavoriteSongsUseCase>(
        GetFavoriteSongsUseCase(repository: repo));
    sl.registerSingleton<FavoritesCubit>(store);
    addTearDown(() async {
      await store.close();
      await sl.reset();
    });
    await tester.pumpWidget(const MaterialApp(home: ProfilePage()));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('User'), findsOneWidget);
    expect(find.byIcon(Icons.person_outline), findsOneWidget);
    expect(find.text('Your favorites belong here'), findsOneWidget);
  });
}
