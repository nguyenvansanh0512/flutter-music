import 'package:flutter/material.dart';
import 'package:spotify/domain/usecases/admin/check_admin_usecase.dart';
import 'package:spotify/presentation/admin/pages/admin_dashboard.dart';
import 'package:spotify/service_locator.dart';
import 'package:spotify/shared/widgets/music_ui.dart';

import 'package:spotify/presentation/intro/pages/get_started.dart';
import 'package:spotify/presentation/home/pages/home.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SplashPage extends StatefulWidget {
  const SplashPage({super.key});

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> {
  @override
  void initState() {
    super.initState();
    redirect();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(child: const MusicWordmark()),
    );
  }

  Future<void> redirect() async {
    await Future.delayed(const Duration(seconds: 2));

    // Check if user is already logged in
    final session = Supabase.instance.client.auth.currentSession;

    if (!mounted) return;
    if (session != null) {
      final admin =
          await sl<CheckAdminUseCase>().call(email: session.user.email);
      if (!mounted) return;
      // User is logged in, go to home

      Navigator.pushReplacement(
          context,
          MaterialPageRoute(
              builder: (BuildContext context) =>
                  admin ? const AdminDashboardPage() : const HomePage()));
    } else {
      // User not logged in, go to get started
      Navigator.pushReplacement(
          context,
          MaterialPageRoute(
              builder: (BuildContext context) => const GetStartedPage()));
    }
  }
}
