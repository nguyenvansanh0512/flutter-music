import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:spotify/shared/widgets/music_ui.dart';
import 'package:spotify/presentation/auth/pages/music_auth.dart';
import 'package:spotify/presentation/auth/pages/signup_or_siginin.dart';
import '../bloc/theme_cubit.dart';

class ChooseModePage extends StatelessWidget {
  const ChooseModePage({super.key});
  @override
  Widget build(BuildContext context) => AuthLayout(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const MusicWordmark(),
        const SizedBox(height: 48),
        Text('Set the mood.', style: Theme.of(context).textTheme.headlineLarge),
        const SizedBox(height: 12),
        const Text('Choose how your music space looks.'),
        const SizedBox(height: 24),
        BlocBuilder<ThemeCubit, ThemeMode>(
            builder: (context, mode) => Column(children: [
                  for (final option in [
                    ThemeMode.dark,
                    ThemeMode.light,
                    ThemeMode.system
                  ])
                    ListTile(leading:Icon(option==ThemeMode.dark?Icons.dark_mode_outlined:option==ThemeMode.light?Icons.light_mode_outlined:Icons.settings_brightness_outlined),title:Text(option.name),trailing:mode==option?const Icon(Icons.check):null,selected:mode==option,onTap:()=>context.read<ThemeCubit>().updateTheme(option))
                ])),
        const SizedBox(height: 24),
        MusicButton(
            label: 'Continue',
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const SignupOrSigninPage())))
      ]));
}
