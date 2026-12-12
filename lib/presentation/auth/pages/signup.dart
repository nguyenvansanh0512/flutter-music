import 'package:flutter/material.dart';
import 'music_auth.dart';

class SignupPage extends StatelessWidget {
  const SignupPage({super.key});
  @override
  Widget build(BuildContext context) => const MusicAuthForm(register: true);
}
