import 'dart:async';

import 'package:flutter/material.dart';

import '../models/cloud_models.dart';
import '../services/cloud.dart';
import '../theme/app_theme.dart';
import 'auth_form.dart';

/// Friend requests on the People tab: ones people sent you (Accept or
/// Decline) and ones you sent that are still waiting (Cancel).
/// Shows nothing when there are none.
class FriendRequestsSection extends StatelessWidget {
  const FriendRequestsSection({super.key});

  Future<void> _accept(BuildContext context, FriendRequest request) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await Cloud.instance.acceptFriendRequest(request);
      messenger.showSnackBar(
        SnackBar(content: Text('You and ${request.fromName} are now friends.')),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(Cloud.friendlyAuthError(e))));
    }
  }

  Future<void> _decline(BuildContext context, FriendRequest request) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await Cloud.instance.declineFriendRequest(request);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(Cloud.friendlyAuthError(e))));
    }
  }

  Future<void> _cancel(BuildContext context, FriendRequest request) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await Cloud.instance.cancelFriendRequest(request);
      messenger.showSnackBar(
        SnackBar(content: Text('Request to ${request.toName} cancelled.')),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(Cloud.friendlyAuthError(e))));
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      StreamBuilder<List<FriendRequest>>(
        stream: Cloud.instance.incomingFriendRequests(),
        builder: (context, snap) {
          final incoming = snap.data ?? const <FriendRequest>[];
          if (incoming.isEmpty) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Friend requests (${incoming.length})',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
                ),
                const SizedBox(height: 8),
                for (final r in incoming)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Avatar(name: r.fromName, colorValue: r.fromColor),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      r.fromName,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 16,
                                      ),
                                    ),
                                    Text(
                                      'wants to be your friend',
                                      style: TextStyle(
                                        color: context.muted,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              FilledButton(
                                onPressed: () => _accept(context, r),
                                child: const Text('Accept'),
                              ),
                              const SizedBox(width: 8),
                              TextButton(
                                onPressed: () => _decline(context, r),
                                child: const Text('Decline'),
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
      ),
      StreamBuilder<List<FriendRequest>>(
        stream: Cloud.instance.outgoingFriendRequests(),
        builder: (context, snap) {
          final outgoing = snap.data ?? const <FriendRequest>[];
          if (outgoing.isEmpty) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Waiting for an answer',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
                ),
                const SizedBox(height: 8),
                for (final r in outgoing)
                  Card(
                    child: ListTile(
                      contentPadding: const EdgeInsets.fromLTRB(14, 2, 6, 2),
                      leading: Avatar(name: r.toName, colorValue: r.toColor),
                      title: Text(
                        r.toName,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: const Text('Request sent'),
                      trailing: TextButton(
                        onPressed: () => _cancel(context, r),
                        child: const Text('Cancel'),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    ],
  );
}

/// Puts a count badge on [child] (a tab icon) while friend requests are
/// waiting for you.
class FriendRequestBadge extends StatefulWidget {
  const FriendRequestBadge({super.key, required this.child});
  final Widget child;

  @override
  State<FriendRequestBadge> createState() => _FriendRequestBadgeState();
}

class _FriendRequestBadgeState extends State<FriendRequestBadge> {
  StreamSubscription<dynamic>? authSub;
  StreamSubscription<List<FriendRequest>>? sub;
  int count = 0;

  @override
  void initState() {
    super.initState();
    authSub = Cloud.instance.authChanges.listen((_) => watch());
    watch();
  }

  @override
  void dispose() {
    authSub?.cancel();
    sub?.cancel();
    super.dispose();
  }

  void watch() {
    sub?.cancel();
    sub = null;
    if (count != 0) {
      count = 0;
      if (mounted) setState(() {});
    }
    if (!Cloud.instance.ready || Cloud.instance.user == null) return;
    sub = Cloud.instance.incomingFriendRequests().listen((list) {
      if (mounted && list.length != count) setState(() => count = list.length);
    }, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) => Badge(
    isLabelVisible: count > 0,
    label: Text('$count'),
    child: widget.child,
  );
}
