import 'package:flutter/material.dart';

import '../services/cloud.dart';
import '../theme/app_theme.dart';
import 'common.dart';

/// Email and password sign-in / sign-up. Used on the Profile tab and inside
/// the group page when someone is not signed in yet.
class AuthForm extends StatefulWidget {
  const AuthForm({super.key});
  @override
  State<AuthForm> createState() => _AuthFormState();
}

class _AuthFormState extends State<AuthForm> {
  final name = TextEditingController();
  final email = TextEditingController();
  final password = TextEditingController();
  bool signUp = false;
  bool busy = false;
  bool hidePassword = true;
  String? error;

  @override
  void dispose() {
    name.dispose();
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    final mail = email.text.trim();
    if (signUp && name.text.trim().isEmpty) {
      setState(() => error = 'Enter your name.');
      return;
    }
    if (mail.isEmpty || password.text.isEmpty) {
      setState(() => error = 'Enter your email and password.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (signUp) {
        await Cloud.instance.signUp(
          name: name.text,
          email: mail,
          password: password.text,
        );
      } else {
        await Cloud.instance.signIn(mail, password.text);
      }
    } catch (e) {
      if (mounted) setState(() => error = Cloud.friendlyAuthError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> google() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await Cloud.instance.signInWithGoogle();
    } catch (e) {
      if (mounted) setState(() => error = Cloud.friendlyAuthError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> forgot() async {
    final mail = email.text.trim();
    if (mail.isEmpty) {
      setState(() => error = 'Enter your email first, then tap this again.');
      return;
    }
    try {
      await Cloud.instance.resetPassword(mail);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Password reset email sent to $mail.')));
    } catch (e) {
      if (mounted) setState(() => error = Cloud.friendlyAuthError(e));
    }
  }

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            signUp ? 'Create your account' : 'Sign in',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          const HintText(
            'An account lets you invite friends to a gala, chat with them and '
            'share your location.',
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: busy ? null : google,
            icon: const Text(
              'G',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 18,
                color: Color(0xFF4285F4),
              ),
            ),
            label: const Text('Continue with Google'),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Expanded(child: Divider()),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Text('or', style: TextStyle(color: context.muted)),
              ),
              const Expanded(child: Divider()),
            ],
          ),
          const SizedBox(height: 12),
          if (signUp) ...[
            TextField(
              controller: name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Your name'),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: email,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'Email'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: password,
            obscureText: hidePassword,
            onSubmitted: (_) => busy ? null : submit(),
            decoration: InputDecoration(
              labelText: 'Password',
              suffixIcon: IconButton(
                icon: Icon(
                  hidePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                ),
                onPressed: () => setState(() => hidePassword = !hidePassword),
              ),
            ),
          ),
          if (error != null) ...[
            const SizedBox(height: 10),
            Text(error!, style: const TextStyle(color: Color(0xFFE05545))),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: busy ? null : submit,
            child: busy
                ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(signUp ? 'Create account' : 'Sign in'),
          ),
          const SizedBox(height: 4),
          TextButton(
            onPressed: busy
                ? null
                : () => setState(() {
                    signUp = !signUp;
                    error = null;
                  }),
            child: Text(
              signUp ? 'I already have an account' : 'New here? Create an account',
              style: TextStyle(color: context.brandColor),
            ),
          ),
          if (!signUp)
            TextButton(
              onPressed: busy ? null : forgot,
              child: Text('Forgot password?', style: TextStyle(color: context.muted)),
            ),
        ],
      ),
    ),
  );
}

/// Round avatar with the person's initial on their chosen colour.
class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.name, required this.colorValue, this.radius = 20});
  final String name;
  final int colorValue;
  final double radius;

  @override
  Widget build(BuildContext context) => CircleAvatar(
    radius: radius,
    backgroundColor: Color(colorValue),
    child: Text(
      name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase(),
      style: TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.bold,
        fontSize: radius * 0.85,
      ),
    ),
  );
}
