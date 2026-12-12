import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:spotify/shared/bloc/favorites/favorites_cubit.dart';
import 'package:spotify/service_locator.dart';

class FavoriteButton extends StatelessWidget {
  final SongEntity songEntity;
  final Function? function;
  final FavoritesCubit? favorites;
  const FavoriteButton(
      {required this.songEntity, this.function, this.favorites, super.key});
  @override
  Widget build(BuildContext context) {
    final store = favorites ??
        (sl.isRegistered<FavoritesCubit>() ? sl<FavoritesCubit>() : null);
    if (store == null) {
      return const Tooltip(
          message: 'Sign in to use favorites.',
          child:
              IconButton(onPressed: null, icon: Icon(Icons.favorite_border)));
    }
    return BlocBuilder<FavoritesCubit, FavoritesState>(
      bloc: store,
      builder: (context, state) {
        final key = songEntity.identity.key;
        final selected = state.keys.contains(key);
        return IconButton(
          color:selected?Theme.of(context).colorScheme.primary:null,
          tooltip:
              state.error ?? (selected ? 'Remove favorite' : 'Add favorite'),
          icon: state.pending.contains(key)
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : Icon(selected ? Icons.favorite : Icons.favorite_border),
          onPressed: state.pending.contains(key)
              ? null
              : () async {
                  final result = await store.toggle(songEntity.identity);
                  if (!context.mounted) return;
                  result.fold(
                      (error) => ScaffoldMessenger.of(context)
                          .showSnackBar(SnackBar(content: Text(error))), (_) {
                    if (function != null) function!();
                  });
                },
        );
      },
    );
  }
}
