import 'package:flutter/material.dart';

import '../models/cloud_models.dart';
import '../models/participant.dart';
import '../services/cloud.dart';
import '../services/people.dart';
import '../theme/app_theme.dart';
import 'auth_form.dart';
import 'common.dart';
import 'participant_dialog.dart';

/// Ways to put someone on a guest list:
///  * pick a friend, or send a friend request by code here (they can be
///    picked once they accept)
///  * type a name for someone who does not have the app
///
/// Returns the people to add. Friends come back as [Participant]s that carry
/// their account id, so they can be invited to the group later.
Future<List<Participant>?> showAddPeopleSheet(
  BuildContext context, {
  required List<Participant> people,
}) => showModalBottomSheet<List<Participant>>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => _AddPeopleSheet(people: people),
);

class _AddPeopleSheet extends StatefulWidget {
  const _AddPeopleSheet({required this.people});
  final List<Participant> people;
  @override
  State<_AddPeopleSheet> createState() => _AddPeopleSheetState();
}

class _AddPeopleSheetState extends State<_AddPeopleSheet> {
  final picked = <String>{};
  final code = TextEditingController();
  bool adding = false;
  String? codeError;
  late final Stream<List<Friend>> friendStream = Cloud.instance.friends();

  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  Future<void> addByName() async {
    final result = await showDialog<Participant>(
      context: context,
      builder: (_) => const ParticipantDialog(),
    );
    if (result != null && mounted) Navigator.pop(context, [result]);
  }

  Future<void> addByCode() async {
    final text = code.text.trim();
    if (text.isEmpty) {
      setState(() => codeError = 'Enter a friend code');
      return;
    }
    setState(() {
      adding = true;
      codeError = null;
    });
    try {
      final outcome = await Cloud.instance.sendFriendRequest(text);
      code.clear();
      if (outcome.nowFriends) picked.add(outcome.person.uid);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              outcome.nowFriends
                  ? '${outcome.person.name} is now your friend.'
                  : 'Request sent to ${outcome.person.name}. You can add '
                        'them once they accept.',
            ),
          ),
        );
      }
    } catch (e) {
      codeError = Cloud.friendlyAuthError(e);
    } finally {
      if (mounted) setState(() => adding = false);
    }
  }

  void done(List<Friend> friends) {
    final result = <Participant>[
      for (final f in friends)
        if (picked.contains(f.uid))
          participantForFriend(widget.people, f.uid, f.name),
    ];
    Navigator.pop(context, result);
  }

  @override
  Widget build(BuildContext context) {
    final cloud = Cloud.instance;
    final signedIn = cloud.ready && cloud.user != null;
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Add people',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 4),
            const HintText(
              'Pick friends who use Outly, or type a name for someone who '
              "doesn't have the app.",
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: addByName,
              icon: const Icon(Icons.edit_outlined),
              label: const Text("Type a name (no app needed)"),
            ),
            const SizedBox(height: 18),
            const Text(
              'Add friends with a friend code',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
            const SizedBox(height: 8),
            if (!signedIn)
              const MessageCard(
                'Sign in on the Profile tab to send friend requests with a friend code.',
              )
            else ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      controller: code,
                      textCapitalization: TextCapitalization.characters,
                      autocorrect: false,
                      decoration: InputDecoration(
                        labelText: 'Friend code',
                        hintText: 'ABC-123',
                        errorText: codeError,
                      ),
                      onSubmitted: (_) => addByCode(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: FilledButton(
                      onPressed: adding ? null : addByCode,
                      child: const Text('Send request'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              StreamBuilder<List<Friend>>(
                stream: friendStream,
                builder: (context, snap) {
                  final friends = snap.data ?? const <Friend>[];
                  if (friends.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: HintText(
                        'No friends yet. Send a request with their friend code.',
                      ),
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final f in friends)
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          secondary: Avatar(name: f.name, colorValue: f.colorValue),
                          title: Text(
                            f.name,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          value: picked.contains(f.uid),
                          onChanged: (v) => setState(
                            () => v == true ? picked.add(f.uid) : picked.remove(f.uid),
                          ),
                        ),
                      const SizedBox(height: 8),
                      FilledButton(
                        onPressed: picked.isEmpty ? null : () => done(friends),
                        style: FilledButton.styleFrom(
                          backgroundColor: context.brandColor,
                          foregroundColor: context.onBrand,
                        ),
                        child: Text(
                          picked.isEmpty
                              ? 'Select friends to add'
                              : 'Add ${picked.length} friend${picked.length == 1 ? '' : 's'}',
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}
