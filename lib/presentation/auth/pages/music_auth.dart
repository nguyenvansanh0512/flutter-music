import 'package:flutter/material.dart';
import 'package:spotify/shared/widgets/music_ui.dart';
import 'package:spotify/presentation/shell/application_frame.dart';
import 'package:spotify/data/models/signin_user_req.dart';
import 'package:spotify/data/models/create_user_req.dart';
import 'package:spotify/domain/usecases/signin_usecase.dart';
import 'package:spotify/domain/usecases/signup_usecase.dart';
import 'package:spotify/domain/usecases/admin/check_admin_usecase.dart';
import 'package:spotify/presentation/admin/pages/admin_dashboard.dart';
import 'package:spotify/service_locator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../home/pages/home.dart';
import 'signin.dart';
import 'signup.dart';

class AuthLayout extends StatelessWidget {
  final Widget child;
  const AuthLayout({super.key, required this.child});
  @override
  Widget build(BuildContext context) => Scaffold(
      body: SafeArea(
          child: LayoutBuilder(
              builder: (context, c) => Row(children: [
                    if (c.maxWidth >= 1000)
                      Expanded(
                          child: SingleChildScrollView(
                              padding: const EdgeInsets.all(32),
                              child: MusicHero(
                                  title: 'A world of sound.\nA space for you.',
                                  description:
                                      'Discover independent music. Build your collection. Make every moment sound better.',
                                  artwork:
                                      const MusicArtwork(seed: 'welcome')))),
                    Expanded(
                        child: Center(
                            child: SingleChildScrollView(
                                padding:
                                    EdgeInsets.all(c.maxWidth < 600 ? 24 : 48),
                                child: ConstrainedBox(
                                    constraints:
                                        const BoxConstraints(maxWidth: 400),
                                    child: child))))
                  ]))));
}

class MusicAuthForm extends StatefulWidget {
  final bool register;
  const MusicAuthForm({super.key, this.register = false});
  @override
  State<MusicAuthForm> createState() => _MusicAuthFormState();
}

class _MusicAuthFormState extends State<MusicAuthForm> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController(),
      email = TextEditingController(),
      password = TextEditingController();
  bool hidden = true, busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    markAppSurface('auth');
  }

  @override
  void dispose() {
    name.dispose();
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy || !form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    final result = widget.register
        ? await sl<SignupUseCase>().call(
            params: CreateUserReq(
                fullName: name.text.trim(),
                email: email.text.trim(),
                password: password.text))
        : await sl<SigninUseCase>().call(
            params: SigninUserReq(
                email: email.text.trim(), password: password.text));
    if (!mounted) return;
    final failure = result.fold<Object?>((e) => e, (_) => null);
    if (failure != null) {
      setState(() {
        busy = false;
        error = failure.toString();
      });
      return;
    }
    final message = result.fold((_) => '', (value) => value.toString());
    if (widget.register &&
        Supabase.instance.client.auth.currentSession == null) {
      musicToast(context, message);
      Navigator.pushReplacement(
          context, MaterialPageRoute(builder: (_) => SigninPage()));
      return;
    }
    final session = Supabase.instance.client.auth.currentSession;
    final admin = !widget.register && session != null
        ? await sl<CheckAdminUseCase>()
            .call(email: session.user.email ?? email.text.trim())
        : false;
    if (!mounted) return;
    final destination = admin ? 'admin' : 'home';
    Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(
            settings: RouteSettings(name: destination),
            builder: (_) =>
                admin ? const AdminDashboardPage() : const HomePage()),
        (_) => false);
  }

  @override
  Widget build(BuildContext context) => AuthLayout(
      child: Form(
          key: form,
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const MusicWordmark(),
            const SizedBox(height: 48),
            Text(widget.register ? 'Your music starts here.' : 'Welcome back.',
                style: Theme.of(context).textTheme.headlineLarge),
            const SizedBox(height: 12),
            Text(
                widget.register
                    ? 'Create an account to collect the music you love.'
                    : 'Sign in and find your next favorite.',
                style: Theme.of(context).textTheme.bodyMedium),
            const SizedBox(height: 32),
            if (widget.register) ...[
              TextFormField(
                  controller: name,
                  enabled: !busy,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.name],
                  decoration: const InputDecoration(labelText: 'Full name'),
                  validator: (v) =>
                      v == null || v.trim().isEmpty ? 'Enter your name' : null),
              const SizedBox(height: 20)
            ],
            TextFormField(
                controller: email,
                enabled: !busy,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(labelText: 'Email'),
                validator: (v) => v == null ||
                        !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                            .hasMatch(v.trim())
                    ? 'Enter a valid email'
                    : null),
            const SizedBox(height: 20),
            TextFormField(
                controller: password,
                enabled: !busy,
                obscureText: hidden,
                autofillHints: [
                  widget.register
                      ? AutofillHints.newPassword
                      : AutofillHints.password
                ],
                onFieldSubmitted: (_) => submit(),
                decoration: InputDecoration(
                    labelText: 'Password',
                    suffixIcon: MusicIconButton(
                        label: hidden ? 'Show password' : 'Hide password',
                        icon: hidden
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        onPressed: () => setState(() => hidden = !hidden))),
                validator: (v) => v == null || v.isEmpty
                    ? 'Enter your password'
                    : widget.register && v.length < 6
                        ? 'Use at least 6 characters'
                        : null),
            if (error != null)
              Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(error!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error))),
            const SizedBox(height: 28),
            SizedBox(
                width: double.infinity,
                child: MusicButton(
                    label: widget.register ? 'Create account' : 'Sign in',
                    onPressed: submit,
                    busy: busy)),
            const SizedBox(height: 24),
            Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(widget.register ? 'Already a member?' : 'New here?'),
              TextButton(
                  onPressed: busy
                      ? null
                      : () => Navigator.pushReplacement(
                          context,
                          MaterialPageRoute(
                              builder: (_) => widget.register
                                  ? SigninPage()
                                  : SignupPage())),
                  child:
                      Text(widget.register ? 'Sign in' : 'Create an account'))
            ]),
            if (Navigator.canPop(context))
              TextButton.icon(
                  onPressed: busy ? null : () => Navigator.pop(context),
                  icon: const Icon(Icons.arrow_back, size: 16),
                  label: const Text('Back'))
          ])));
}
