import 'package:flutter/material.dart';
import 'package:spotify/shared/widgets/music_ui.dart';
import 'package:spotify/presentation/shell/application_frame.dart';
import 'package:spotify/presentation/admin/pages/admin_login.dart';
import 'music_auth.dart';
import 'signin.dart';
import 'signup.dart';

class SignupOrSigninPage extends StatelessWidget {
  const SignupOrSigninPage({super.key});
  @override
  Widget build(BuildContext context) {
    markAppSurface('auth');
    return AuthLayout(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const MusicWordmark(),
      const SizedBox(height: 48),
      Text('Let the music\nfind you.',
          style: Theme.of(context).textTheme.displayMedium),
      const SizedBox(height: 20),
      const Text(
          'Independent sounds. Personal collections. One place to listen.'),
      const SizedBox(height: 32),
      SizedBox(
          width: double.infinity,
          child: MusicButton(
              label: 'Create account',
              onPressed: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const SignupPage())))),
      const SizedBox(height: 12),
      SizedBox(
          width: double.infinity,
          child: MusicButton(
              label: 'Sign in',
              secondary: true,
              onPressed: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const SigninPage())))),
      const SizedBox(height: 32),
      TextButton.icon(
          onPressed: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => const AdminLoginPage())),
          icon: const Icon(Icons.admin_panel_settings_outlined, size: 18),
          label: const Text('Admin workspace'))
    ]));
  }
}
