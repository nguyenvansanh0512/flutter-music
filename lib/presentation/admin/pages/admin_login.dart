import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:spotify/shared/widgets/music_ui.dart';
import 'package:spotify/presentation/auth/pages/music_auth.dart';
import 'package:spotify/core/extensions/is_dark_mode.dart';
import 'package:spotify/core/theme/app_colors.dart';
import 'package:spotify/data/models/signin_user_req.dart';
import 'package:spotify/domain/usecases/admin/check_admin_usecase.dart';
import 'package:spotify/domain/usecases/signin_usecase.dart';
import 'package:spotify/presentation/admin/pages/admin_dashboard.dart';
import 'package:spotify/service_locator.dart';

import 'package:spotify/shared/widgets/basic_app_button.dart';

class AdminLoginPage extends StatefulWidget {
  const AdminLoginPage({super.key});

  @override
  State<AdminLoginPage> createState() => _AdminLoginPageState();
}

class _AdminLoginPageState extends State<AdminLoginPage> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _isLoading = false;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_isLoading) return;
    if (_emailController.text.isEmpty || _passwordController.text.isEmpty) {
      _showSnackBar('Please fill in all fields');
      return;
    }

    setState(() => _isLoading = true);

    var result = await sl<SigninUseCase>().call(
      params: SigninUserReq(
        email: _emailController.text,
        password: _passwordController.text,
      ),
    );

    if (!mounted) return;
    if (result.isRight()) {
      final isAdmin =
          await sl<CheckAdminUseCase>().call(email: _emailController.text);
      if (!isAdmin) {
        await Supabase.instance.client.auth.signOut();
        if (!mounted) return;
        setState(() => _isLoading = false);
        _showSnackBar(
            'Access denied. Admin permission is required in the database.');
        return;
      }
    }
    if (!mounted) return;
    setState(() => _isLoading = false);

    result.fold(
      (error) => _showSnackBar(error),
      (success) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const AdminDashboardPage()),
        );
      },
    );
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AuthLayout(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const MusicWordmark(),
      const SizedBox(height: 40),
      _buildHeader(),
      const SizedBox(height: 32),
      _buildEmailField(),
      const SizedBox(height: 20),
      _buildPasswordField(),
      const SizedBox(height: 28),
      SizedBox(width: double.infinity, child: _buildLoginButton()),
      TextButton.icon(
          onPressed: _isLoading ? null : () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back, size: 16),
          label: const Text('Back'))
    ]));
  }

  Widget _buildHeader() {
    return Column(
      children: [
        Icon(
          Icons.admin_panel_settings,
          size: 36,
          color: AppColors.primary,
        ),
        const SizedBox(height: 20),
        const Text(
          'Admin Login',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 25,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Sign in to manage songs',
          style: TextStyle(
            fontSize: 14,
            color: context.isDarkMode ? AppColors.grey : Colors.grey[600],
          ),
        ),
      ],
    );
  }

  Widget _buildEmailField() {
    return TextField(
      controller: _emailController,
      keyboardType: TextInputType.emailAddress,
      decoration: const InputDecoration(
        labelText: 'Admin email',
        prefixIcon: Icon(Icons.email_outlined),
      ).applyDefaults(Theme.of(context).inputDecorationTheme),
    );
  }

  Widget _buildPasswordField() {
    return TextField(
      controller: _passwordController,
      obscureText: _obscurePassword,
      decoration: InputDecoration(
        labelText: 'Password',
        prefixIcon: const Icon(Icons.lock_outline),
        suffixIcon: IconButton(
          icon: Icon(
            _obscurePassword ? Icons.visibility_off : Icons.visibility,
          ),
          onPressed: () {
            setState(() => _obscurePassword = !_obscurePassword);
          },
        ),
      ).applyDefaults(Theme.of(context).inputDecorationTheme),
    );
  }

  Widget _buildLoginButton() {
    return _isLoading
        ? const CircularProgressIndicator(color: AppColors.primary)
        : BasicAppButton(
            onPressed: _login,
            title: 'Login as Admin',
          );
  }
}
