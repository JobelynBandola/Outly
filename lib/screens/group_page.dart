import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../models/cloud_models.dart';
import '../models/gala.dart';
import '../services/cloud.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_form.dart';
import '../widgets/common.dart';
import 'group_chat_tab.dart';
import 'group_map_tab.dart';

/// Group space for one gala: chat, live locations and who has access.
///
/// [localGala] is the owner's own copy. It is only needed so the owner can
/// start the group; everyone else reaches this page from a gala that is
/// already shared.
class GroupPage extends StatefulWidget {
  const GroupPage({
    super.key,
    required this.galaId,
    required this.title,
    this.localGala,
    this.initialTab = 0,
  });
  final String galaId;
  final String title;
  final Gala? localGala;

  /// 0 chat, 1 tracker, 2 people.
  final int initialTab;
  @override
  State<GroupPage> createState() => _GroupPageState();
}

class _GroupPageState extends State<GroupPage> {
  late final LocationSharer sharer = LocationSharer(widget.galaId);

  @override
  void dispose() {
    sharer.dispose();
    super.dispose();
  }

  Scaffold shell(Widget body, {PreferredSizeWidget? bottom}) => Scaffold(
    appBar: AppBar(
      title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      bottom: bottom,
    ),
    body: body,
  );

  Widget centered(Widget child) => ListView(
    padding: const EdgeInsets.all(20),
    children: [child],
  );

  @override
  Widget build(BuildContext context) {
    final cloud = Cloud.instance;
    if (!cloud.ready) return shell(centered(MessageCard(cloud.initError)));
    return StreamBuilder<User?>(
      stream: cloud.authChanges,
      initialData: cloud.user,
      builder: (context, auth) {
        if (auth.data == null) {
          return shell(
            centered(
              const Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [AuthForm()],
              ),
            ),
          );
        }
        return StreamBuilder<SharedGala?>(
          stream: cloud.group(widget.galaId),
          builder: (context, snap) {
            if (snap.hasError) {
              return shell(
                centered(const MessageCard('You do not have access to this gala.')),
              );
            }
            if (snap.connectionState == ConnectionState.waiting) {
              return shell(const Center(child: CircularProgressIndicator()));
            }
            final group = snap.data;
            if (group == null) return shell(centered(_StartCard(gala: widget.localGala)));
            if (group.member(cloud.uid) == null) {
              return shell(centered(const MessageCard('You are not a member of this group.')));
            }
            return DefaultTabController(
              length: 3,
              initialIndex: widget.initialTab.clamp(0, 2),
              child: shell(
                TabBarView(
                  children: [
                    GroupChatTab(group: group),
                    GroupMapTab(group: group, sharer: sharer),
                    _PeopleTab(group: group, sharer: sharer),
                  ],
                ),
                bottom: const TabBar(
                  tabs: [
                    Tab(icon: Icon(Icons.forum_rounded), text: 'Chat'),
                    Tab(icon: Icon(Icons.my_location_rounded), text: 'Tracker'),
                    Tab(icon: Icon(Icons.group_outlined), text: 'People'),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _StartCard extends StatefulWidget {
  const _StartCard({required this.gala});
  final Gala? gala;
  @override
  State<_StartCard> createState() => _StartCardState();
}

class _StartCardState extends State<_StartCard> {
  bool busy = false;

  Future<void> start() async {
    final gala = widget.gala;
    if (gala == null) return;
    setState(() => busy = true);
    try {
      await Cloud.instance.startGroup(gala);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(Cloud.friendlyAuthError(e))));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.gala == null) {
      return const MessageCard('This gala has no group yet.');
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.groups_2_outlined, size: 36, color: context.brandColor),
            const SizedBox(height: 10),
            const Text(
              'Start a group for this gala',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            const HintText(
              'This saves the plan online so you can invite friends, chat '
              'with them and see each other on a map. You choose who is '
              'invited and what each person can do. Sharing your location is '
              'always optional and off until someone turns it on.',
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: busy ? null : start,
              icon: const Icon(Icons.rocket_launch_outlined),
              label: const Text('Start group'),
            ),
          ],
        ),
      ),
    );
  }
}

class _PeopleTab extends StatelessWidget {
  const _PeopleTab({required this.group, required this.sharer});
  final SharedGala group;
  final LocationSharer sharer;

  void say(BuildContext context, String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> invite(BuildContext context) async {
    final result = await showModalBottomSheet<_InviteChoice>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _InviteSheet(group: group),
    );
    if (result == null || !context.mounted) return;
    try {
      if (result.friend != null) {
        await Cloud.instance.inviteFriend(
          gala: group,
          friend: result.friend!,
          role: result.role,
        );
        if (context.mounted) {
          say(context, 'Invited ${result.friend!.name}. They will see it in Outly.');
        }
        return;
      }
      await Cloud.instance.invite(gala: group, email: result.email, role: result.role);
      if (!context.mounted) return;
      say(context, 'Invitation saved for ${result.email}.');
      await SharePlus.instance.share(
        ShareParams(
          subject: 'Join "${group.name}" on Outly',
          text:
              'I invited you to "${group.name}" on Outly. Install the app and '
              'sign up with ${result.email} to join the group.',
        ),
      );
    } catch (e) {
      if (context.mounted) say(context, Cloud.friendlyAuthError(e));
    }
  }

  Future<void> changeRole(BuildContext context, GroupMember member, String role) async {
    try {
      await Cloud.instance.setRole(group.id, member, role);
    } catch (e) {
      if (context.mounted) say(context, Cloud.friendlyAuthError(e));
    }
  }

  Future<void> answer(BuildContext context, String rsvp) async {
    try {
      await Cloud.instance.setRsvp(group.id, rsvp);
      // Someone who passed should not keep showing up on the tracker.
      if (rsvp == 'pass') await sharer.stop();
    } catch (e) {
      if (context.mounted) say(context, Cloud.friendlyAuthError(e));
    }
  }

  Future<bool> confirm(BuildContext context, String title, String body, String action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> remove(BuildContext context, GroupMember member) async {
    if (!await confirm(
      context,
      'Remove ${member.name}?',
      'They will lose access to this gala, its chat and locations.',
      'Remove',
    )) {
      return;
    }
    try {
      await Cloud.instance.removeMember(group.id, member.uid);
    } catch (e) {
      if (context.mounted) say(context, Cloud.friendlyAuthError(e));
    }
  }

  Future<void> leave(BuildContext context) async {
    if (!await confirm(
      context,
      'Leave this group?',
      'You will no longer see this gala. You can be invited again.',
      'Leave',
    )) {
      return;
    }
    final me = Cloud.instance.uid!;
    try {
      await Cloud.instance.stopSharingLocation(group.id);
      await Cloud.instance.removeMember(group.id, me);
      if (context.mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (e) {
      if (context.mounted) say(context, Cloud.friendlyAuthError(e));
    }
  }

  Future<void> stopGroup(BuildContext context) async {
    if (!await confirm(
      context,
      'Stop this group?',
      'The chat, shared locations and invitations are deleted and everyone '
          'loses access. Your own gala stays on this phone.',
      'Stop group',
    )) {
      return;
    }
    try {
      await Cloud.instance.stopGroup(group.id);
    } catch (e) {
      if (context.mounted) say(context, Cloud.friendlyAuthError(e));
    }
  }

  Color rsvpColor(BuildContext context, String rsvp) => switch (rsvp) {
    'going' => const Color(0xFF2E7D32),
    'deciding' => const Color(0xFFD98A00),
    _ => const Color(0xFFE05545),
  };

  IconData rsvpIcon(String rsvp) => switch (rsvp) {
    'going' => Icons.check_circle,
    'deciding' => Icons.help,
    _ => Icons.cancel,
  };

  @override
  Widget build(BuildContext context) {
    final me = Cloud.instance.uid;
    final isOwner = group.ownerId == me;
    final mine = group.rsvpOf(me);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
      children: [
        // Your own answer.
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Are you going?',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 'going', label: Text('Going')),
                      ButtonSegment(value: 'deciding', label: Text('Deciding')),
                      ButtonSegment(value: 'pass', label: Text('Pass')),
                    ],
                    selected: {mine},
                    onSelectionChanged: (value) => answer(context, value.first),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        // Who is coming.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Wrap(
            spacing: 14,
            runSpacing: 4,
            children: [
              for (final r in rsvpValues)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(rsvpIcon(r), size: 16, color: rsvpColor(context, r)),
                    const SizedBox(width: 4),
                    Text(
                      '${group.countRsvp(r)} ${rsvpLabels[r]!.toLowerCase()}',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (isOwner)
          FilledButton.icon(
            onPressed: () => invite(context),
            icon: const Icon(Icons.person_add_alt_1),
            label: const Text('Invite a friend'),
          ),
        const SizedBox(height: 12),
        Card(
          child: Column(
            children: [
              for (final m in group.members)
                ListTile(
                  leading: Avatar(name: m.name, colorValue: m.colorValue),
                  title: Text(
                    m.uid == me ? '${m.name} (you)' : m.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Row(
                    children: [
                      Icon(rsvpIcon(m.rsvp), size: 14, color: rsvpColor(context, m.rsvp)),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          '${rsvpLabels[m.rsvp]} · ${roleLabels[m.role] ?? m.role}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  trailing: isOwner && !m.isOwner
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            PopupMenuButton<String>(
                              tooltip: 'Change access',
                              icon: const Icon(Icons.tune),
                              onSelected: (value) => changeRole(context, m, value),
                              itemBuilder: (_) => [
                                for (final role in inviteRoles)
                                  CheckedPopupMenuItem<String>(
                                    value: role,
                                    checked: m.role == role,
                                    child: Text(roleLabels[role]!),
                                  ),
                              ],
                            ),
                            IconButton(
                              tooltip: 'Remove from group',
                              icon: const Icon(
                                Icons.person_remove_outlined,
                                color: Color(0xFFE05545),
                              ),
                              onPressed: () => remove(context, m),
                            ),
                          ],
                        )
                      : null,
                ),
            ],
          ),
        ),
        if (isOwner)
          StreamBuilder<List<GroupInvite>>(
            stream: Cloud.instance.invitesForGala(group.id),
            builder: (context, snap) {
              final invites = snap.data ?? const <GroupInvite>[];
              if (invites.isEmpty) return const SizedBox.shrink();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 20),
                  const Text(
                    'Invitations',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                  ),
                  const SizedBox(height: 8),
                  Card(
                    child: Column(
                      children: [
                        for (final inv in invites)
                          ListTile(
                            leading: Icon(
                              inv.declined ? Icons.cancel : Icons.mail_outline,
                              color: inv.declined ? const Color(0xFFE05545) : null,
                            ),
                            title: Text(inv.label),
                            subtitle: Text(
                              inv.declined
                                  ? 'Passed'
                                  : 'Waiting · ${roleLabels[inv.role] ?? inv.role}',
                            ),
                            trailing: IconButton(
                              tooltip: inv.declined ? 'Clear' : 'Cancel invitation',
                              icon: const Icon(Icons.close),
                              onPressed: () => Cloud.instance.cancelInvite(inv),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        const SizedBox(height: 24),
        if (isOwner)
          OutlinedButton.icon(
            onPressed: () => stopGroup(context),
            icon: const Icon(Icons.delete_outline, color: Color(0xFFE05545)),
            label: const Text('Stop group', style: TextStyle(color: Color(0xFFE05545))),
          )
        else
          OutlinedButton.icon(
            onPressed: () => leave(context),
            icon: const Icon(Icons.logout),
            label: const Text('Leave group'),
          ),
      ],
    );
  }
}

/// What the owner picked in the invite sheet: a friend, or an email address.
class _InviteChoice {
  const _InviteChoice.withFriend(this.friend, this.role) : email = '';
  const _InviteChoice.withEmail(this.email, this.role) : friend = null;
  final Friend? friend;
  final String email;
  final String role;
}

class _InviteSheet extends StatefulWidget {
  const _InviteSheet({required this.group});
  final SharedGala group;
  @override
  State<_InviteSheet> createState() => _InviteSheetState();
}

class _InviteSheetState extends State<_InviteSheet> {
  String role = 'member';
  late final Stream<List<Friend>> friendStream = Cloud.instance.friends();

  Future<void> byEmail() async {
    final result = await showDialog<({String email, String role})>(
      context: context,
      builder: (_) => const _InviteDialog(),
    );
    if (result != null && mounted) {
      Navigator.pop(context, _InviteChoice.withEmail(result.email, result.role));
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Invite to this gala',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 12),
          const Text('What can they do?', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              segments: [
                for (final r in inviteRoles)
                  ButtonSegment(value: r, label: Text(roleLabels[r]!)),
              ],
              selected: {role},
              onSelectionChanged: (v) => setState(() => role = v.first),
            ),
          ),
          const SizedBox(height: 4),
          HintText(roleHints[role]!),
          const SizedBox(height: 14),
          const Text('Friends', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          StreamBuilder<List<Friend>>(
            stream: friendStream,
            builder: (context, snap) {
              final available = [
                for (final f in snap.data ?? const <Friend>[])
                  if (widget.group.member(f.uid) == null) f,
              ];
              if (available.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: HintText(
                    'No friends to invite. Add friends with a friend code on the '
                    'People tab, or invite by email below.',
                  ),
                );
              }
              return Column(
                children: [
                  for (final f in available)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Avatar(name: f.name, colorValue: f.colorValue),
                      title: Text(
                        f.name,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      trailing: FilledButton.tonal(
                        onPressed: () =>
                            Navigator.pop(context, _InviteChoice.withFriend(f, role)),
                        child: const Text('Invite'),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 6),
          TextButton.icon(
            onPressed: byEmail,
            icon: const Icon(Icons.mail_outline),
            label: const Text('Invite by email instead'),
          ),
        ],
      ),
    ),
  );
}

class _InviteDialog extends StatefulWidget {
  const _InviteDialog();
  @override
  State<_InviteDialog> createState() => _InviteDialogState();
}

class _InviteDialogState extends State<_InviteDialog> {
  final email = TextEditingController();
  String role = 'member';
  String? error;

  @override
  void dispose() {
    email.dispose();
    super.dispose();
  }

  void submit() {
    final text = email.text.trim().toLowerCase();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(text)) {
      setState(() => error = 'Enter a valid email address');
      return;
    }
    Navigator.pop(context, (email: text, role: role));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Invite to this gala'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: email,
            autofocus: true,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: InputDecoration(labelText: 'Their email', errorText: error),
          ),
          const SizedBox(height: 14),
          const Text('What can they do?', style: TextStyle(fontWeight: FontWeight.w700)),
          RadioGroup<String>(
            groupValue: role,
            onChanged: (value) => setState(() => role = value ?? role),
            child: Column(
              children: [
                for (final r in inviteRoles)
                  RadioListTile<String>(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: r,
                    title: Text(roleLabels[r]!),
                    subtitle: Text(roleHints[r]!),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(onPressed: submit, child: const Text('Invite')),
    ],
  );
}
