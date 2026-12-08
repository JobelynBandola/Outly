import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../models/cloud_models.dart';
import '../services/cloud.dart';
import '../services/location_sharing.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_form.dart';
import '../widgets/common.dart';

/// Profile tab: sign in, edit your profile, your friend code.
class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    final cloud = Cloud.instance;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
      children: [
        const Text(
          'Profile',
          style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: -0.5),
        ),
        const SizedBox(height: 4),
        const HintText('Your account for inviting friends, group chat and sharing location.'),
        const SizedBox(height: 18),
        if (!cloud.ready)
          MessageCard(cloud.initError)
        else
          StreamBuilder<User?>(
            stream: cloud.authChanges,
            initialData: cloud.user,
            builder: (context, snap) {
              final user = snap.data;
              if (user == null) return const AuthForm();
              return _SignedIn(user: user);
            },
          ),
      ],
    );
  }
}

class _SignedIn extends StatelessWidget {
  const _SignedIn({required this.user});
  final User user;

  Future<void> editProfile(BuildContext context, UserProfile profile) async {
    final result = await showDialog<_ProfileEdit>(
      context: context,
      builder: (_) => _ProfileDialog(profile: profile),
    );
    if (result == null) return;
    try {
      await Cloud.instance.updateProfile(
        name: result.name,
        bio: result.bio,
        color: result.color,
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(Cloud.friendlyAuthError(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cloud = Cloud.instance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StreamBuilder<UserProfile?>(
          stream: cloud.profileStream(),
          builder: (context, snap) {
            final profile =
                snap.data ??
                UserProfile(
                  uid: user.uid,
                  displayName: user.displayName ?? '',
                  email: user.email ?? '',
                );
            final name = profile.displayName.isEmpty
                ? (user.email ?? 'Me').split('@').first
                : profile.displayName;
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Avatar(name: name, colorValue: profile.colorValue, radius: 30),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                              ),
                              Text(user.email ?? '', style: TextStyle(color: context.muted)),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Edit profile',
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () => editProfile(
                            context,
                            UserProfile(
                              uid: profile.uid,
                              displayName: name,
                              email: profile.email,
                              bio: profile.bio,
                              colorValue: profile.colorValue,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (profile.bio.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(profile.bio, style: const TextStyle(height: 1.35)),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 12),
        const FriendCodeCard(),
        const SizedBox(height: 12),
        if (!user.emailVerified) const _VerifyCard(),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () async {
            // Stop sharing (and remove shared positions) while still signed in.
            await LocationSharing.instance.stopAll();
            await cloud.signOut();
          },
          icon: const Icon(Icons.logout),
          label: const Text('Sign out'),
        ),
      ],
    );
  }
}

class _VerifyCard extends StatefulWidget {
  const _VerifyCard();
  @override
  State<_VerifyCard> createState() => _VerifyCardState();
}

class _VerifyCardState extends State<_VerifyCard> {
  bool busy = false;

  void say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> check() async {
    setState(() => busy = true);
    try {
      await Cloud.instance.refreshUser();
      if (!Cloud.instance.verified) say('Not verified yet. Open the link in the email first.');
    } catch (e) {
      say(Cloud.friendlyAuthError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> resend() async {
    try {
      await Cloud.instance.resendVerification();
      say('Verification email sent.');
    } catch (e) {
      say(Cloud.friendlyAuthError(e));
    }
  }

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.mark_email_unread_outlined, color: Color(0xFFD98A00)),
              const SizedBox(width: 8),
              const Text(
                'Verify your email',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const HintText(
            'We sent you a link. Verifying lets you accept invitations to '
            "other people's galas.",
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              FilledButton(
                onPressed: busy ? null : check,
                child: const Text("I've verified"),
              ),
              const SizedBox(width: 8),
              TextButton(onPressed: resend, child: const Text('Resend email')),
            ],
          ),
        ],
      ),
    ),
  );
}

class _ProfileEdit {
  const _ProfileEdit(this.name, this.bio, this.color);
  final String name;
  final String bio;
  final int color;
}

class _ProfileDialog extends StatefulWidget {
  const _ProfileDialog({required this.profile});
  final UserProfile profile;
  @override
  State<_ProfileDialog> createState() => _ProfileDialogState();
}

class _ProfileDialogState extends State<_ProfileDialog> {
  late final TextEditingController name;
  late final TextEditingController bio;
  late int color;
  String? nameError;

  @override
  void initState() {
    super.initState();
    name = TextEditingController(text: widget.profile.displayName);
    bio = TextEditingController(text: widget.profile.bio);
    color = widget.profile.colorValue;
  }

  @override
  void dispose() {
    name.dispose();
    bio.dispose();
    super.dispose();
  }

  void save() {
    if (name.text.trim().isEmpty) {
      setState(() => nameError = 'Enter a name');
      return;
    }
    Navigator.pop(context, _ProfileEdit(name.text.trim(), bio.text.trim(), color));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Edit profile'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: name,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(labelText: 'Name', errorText: nameError),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: bio,
            maxLines: 3,
            maxLength: 160,
            decoration: const InputDecoration(labelText: 'About you (optional)'),
          ),
          const SizedBox(height: 8),
          const Text('Colour', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final value in avatarColors)
                GestureDetector(
                  onTap: () => setState(() => color = value),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: Color(value),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: color == value ? context.onBrand : Colors.transparent,
                        width: 3,
                      ),
                      boxShadow: color == value
                          ? [BoxShadow(color: Color(value), blurRadius: 6)]
                          : null,
                    ),
                    child: color == value
                        ? const Icon(Icons.check, color: Colors.white, size: 18)
                        : null,
                  ),
                ),
            ],
          ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(onPressed: save, child: const Text('Save')),
    ],
  );
}

/// Shows your own friend code with copy and share buttons.
class FriendCodeCard extends StatelessWidget {
  const FriendCodeCard({super.key});

  @override
  Widget build(BuildContext context) => StreamBuilder<UserProfile?>(
    stream: Cloud.instance.profileStream(),
    builder: (context, snap) {
      final code = snap.data?.friendCode ?? '';
      final pretty = prettyFriendCode(code);
      return Card(
        color: context.soft,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Your friend code',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
              ),
              const SizedBox(height: 6),
              Text(
                code.isEmpty ? 'Creating your code…' : pretty,
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 3,
                  color: context.brandColor,
                ),
              ),
              const SizedBox(height: 4),
              HintText(
                'Share it so friends can send you a request. They only see your name.',
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: code.isEmpty
                        ? null
                        : () async {
                            await Clipboard.setData(ClipboardData(text: pretty));
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Friend code copied.')),
                              );
                            }
                          },
                    icon: const Icon(Icons.copy, size: 18),
                    label: const Text('Copy'),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: code.isEmpty
                        ? null
                        : () => SharePlus.instance.share(
                            ShareParams(
                              text:
                                  'Add me on Outly! Open Outly, go to People, '
                                  'and send me a friend request with my code: $pretty',
                            ),
                          ),
                    icon: const Icon(Icons.ios_share, size: 18),
                    label: const Text('Share'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}
