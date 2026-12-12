import 'package:flutter/material.dart';
import 'package:spotify/shared/widgets/music_ui.dart';
import 'package:spotify/presentation/auth/pages/music_auth.dart';
import 'package:spotify/presentation/choose_mode/pages/choose_mode.dart';

class GetStartedPage extends StatelessWidget {
  const GetStartedPage({super.key});
  @override
  Widget build(BuildContext context) => AuthLayout(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const MusicWordmark(),
        const SizedBox(height: 48),
        Text('Life sounds\nbetter here.',
            style: Theme.of(context).textTheme.displayMedium),
        const SizedBox(height: 20),
        const Text(
            'Discover independent artists and build a library that sounds like you.'),
        const SizedBox(height: 32),
        MusicButton(
            label: 'Get started',
            icon: Icons.arrow_forward,
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const ChooseModePage())))
      ]));
}
