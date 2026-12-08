import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../models/cloud_models.dart';
import '../services/cloud.dart';
import '../theme/app_theme.dart';
import 'common.dart';

/// Pending gala invitations (answer them right here). Galas other people
/// shared with you are listed in the "Shared with you" tab on the home screen.
/// Shows nothing when signed out.
class SharedSection extends StatelessWidget {
  const SharedSection({super.key});

  @override
  Widget build(BuildContext context) {
    final cloud = Cloud.instance;
    if (!cloud.ready) return const SizedBox.shrink();
    return StreamBuilder<User?>(
      stream: cloud.authChanges,
      initialData: cloud.user,
      builder: (context, snap) {
        final user = snap.data;
        if (user == null) return const SizedBox.shrink();
        // Invitations sent to a friend account arrive without email
        // verification; ones sent by email still need a verified email.
        return _Invitations(key: ValueKey('${user.uid}-${user.emailVerified}'));
      },
    );
  }
}

class _Invitations extends StatefulWidget {
  const _Invitations({super.key});
  @override
  State<_Invitations> createState() => _InvitationsState();
}

class _InvitationsState extends State<_Invitations> {
  // Created once so rebuilds do not re-subscribe to Firestore.
  late final Stream<List<GroupInvite>> invites = Cloud.instance.myInvites();

  /// [rsvp] is going, deciding or pass.
  Future<void> answer(GroupInvite invite, String rsvp) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (rsvp == 'pass') {
        await Cloud.instance.declineInvite(invite);
        messenger.showSnackBar(
          SnackBar(content: Text('You passed on "${invite.galaName}".')),
        );
      } else {
        await Cloud.instance.acceptInvite(invite, rsvp: rsvp);
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              rsvp == 'going'
                  ? 'You are going to "${invite.galaName}". Find it in the Shared with you tab.'
                  : 'Marked as deciding for "${invite.galaName}". You can change it any time.',
            ),
          ),
        );
      }
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(Cloud.friendlyAuthError(e))));
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<GroupInvite>>(
    stream: invites,
    builder: (context, snap) {
      final list = snap.data ?? const <GroupInvite>[];
      if (list.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Invitations',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: -0.4),
            ),
            const SizedBox(height: 12),
            for (final invite in list)
              Card(
                color: context.soft,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        invite.galaName,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${invite.invitedByName.isEmpty ? 'Someone' : invite.invitedByName} '
                        'invited you · ${roleLabels[invite.role] ?? invite.role}',
                        style: TextStyle(color: context.muted, fontSize: 13),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          FilledButton(
                            onPressed: () => answer(invite, 'going'),
                            child: const Text("I'm going"),
                          ),
                          FilledButton.tonal(
                            onPressed: () => answer(invite, 'deciding'),
                            child: const Text('Deciding'),
                          ),
                          TextButton(
                            onPressed: () => answer(invite, 'pass'),
                            child: const Text('Pass'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}
