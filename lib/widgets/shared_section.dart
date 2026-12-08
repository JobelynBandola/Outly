import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../core/format.dart';
import '../models/cloud_models.dart';
import '../services/cloud.dart';
import '../theme/app_theme.dart';
import 'common.dart';

/// Galas other people shared with you, plus a banner when you have pending
/// invitations. Shows nothing when signed out.
class SharedSection extends StatelessWidget {
  const SharedSection({
    super.key,
    required this.groups,
    required this.onOpen,
    required this.onOpenProfile,
  });
  final List<SharedGala> groups;
  final void Function(SharedGala) onOpen;
  final VoidCallback onOpenProfile;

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
        final shared = [
          for (final g in groups)
            if (g.ownerId != user.uid) g,
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _InviteBanner(
              key: ValueKey('${user.uid}-${user.emailVerified}'),
              onTap: onOpenProfile,
            ),
            if (shared.isNotEmpty) ...[
              const SizedBox(height: 22),
              const Text(
                'Shared with you',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: -0.4),
              ),
              const SizedBox(height: 12),
              for (final g in shared)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Card(
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      leading: Icon(Icons.groups_2_outlined, color: context.brandColor),
                      title: Text(
                        g.name,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: Text(
                        '${shortDateRange(g.toGala().date, g.toGala().endDate)}'
                        ' · ${rsvpLabels[g.rsvpOf(user.uid)] ?? ''}'
                        ' · ${roleLabels[g.roleOf(user.uid)] ?? ''}',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => onOpen(g),
                    ),
                  ),
                ),
            ],
          ],
        );
      },
    );
  }
}

class _InviteBanner extends StatefulWidget {
  const _InviteBanner({super.key, required this.onTap});
  final VoidCallback onTap;
  @override
  State<_InviteBanner> createState() => _InviteBannerState();
}

class _InviteBannerState extends State<_InviteBanner> {
  // Created once so rebuilds do not re-subscribe to Firestore.
  late final Stream<List<GroupInvite>> invites = Cloud.instance.myInvites();

  @override
  Widget build(BuildContext context) => StreamBuilder<List<GroupInvite>>(
    stream: invites,
    builder: (context, snap) {
      final count = snap.data?.length ?? 0;
      if (count == 0) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Card(
          color: context.soft,
          child: ListTile(
            leading: Icon(Icons.mail_outline, color: context.brandColor),
            title: Text(
              count == 1 ? 'You have 1 invitation' : 'You have $count invitations',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: const Text('Tap to view'),
            trailing: const Icon(Icons.chevron_right),
            onTap: widget.onTap,
          ),
        ),
      );
    },
  );
}
