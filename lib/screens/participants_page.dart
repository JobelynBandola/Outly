import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../models/cloud_models.dart';
import '../models/participant.dart';
import '../services/cloud.dart';
import '../services/local_store.dart';
import '../services/people.dart';
import '../theme/app_theme.dart';
import '../widgets/add_people_sheet.dart';
import '../widgets/common.dart';
import '../widgets/participant_dialog.dart';

class ParticipantsPage extends StatefulWidget {
  const ParticipantsPage({
    super.key,
    required this.people,
    required this.store,
    required this.onChanged,
  });
  final List<Participant> people;
  final LocalStore store;
  final VoidCallback onChanged;

  @override
  State<ParticipantsPage> createState() => _ParticipantsPageState();
}

class _ParticipantsPageState extends State<ParticipantsPage> {
  final codeInput = TextEditingController();
  String? codeError;
  bool addingFriend = false;
  StreamSubscription<dynamic>? authSub;
  StreamSubscription<List<Friend>>? friendSub;

  @override
  void initState() {
    super.initState();
    authSub = Cloud.instance.authChanges.listen((_) => watchFriends());
    watchFriends();
  }

  @override
  void dispose() {
    authSub?.cancel();
    friendSub?.cancel();
    codeInput.dispose();
    super.dispose();
  }

  /// Keeps "Your people" in step with your friends: everyone you add (or who
  /// adds you) with a friend code shows up here, with their latest name.
  void watchFriends() {
    friendSub?.cancel();
    friendSub = null;
    if (!Cloud.instance.ready || Cloud.instance.user == null) return;
    friendSub = Cloud.instance.friends().listen(syncFriends, onError: (_) {});
  }

  Future<void> syncFriends(List<Friend> friends) async {
    final people = await widget.store.participants();
    var changed = false;
    for (final f in friends) {
      final i = people.indexWhere((p) => p.uid == f.uid);
      if (i == -1) {
        people.add(Participant(name: f.name, email: '', uid: f.uid));
        changed = true;
      } else if (people[i].name != f.name) {
        final old = people[i];
        people[i] = Participant(
          id: old.id,
          name: f.name,
          email: old.email,
          availableDates: old.availableDates,
          uid: old.uid,
        );
        changed = true;
      }
    }
    if (!changed) return;
    await widget.store.saveParticipants(people);
    if (mounted) widget.onChanged();
  }

  void say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> savePerson(Participant result) async {
    final list = [...widget.people];
    final index = list.indexWhere((person) => person.id == result.id);
    if (index == -1) {
      list.add(result);
    } else {
      list[index] = result;
    }
    await widget.store.saveParticipants(list);
    widget.onChanged();
  }

  Future<void> edit(Participant person) async {
    final result = await showDialog<Participant>(
      context: context,
      builder: (_) => ParticipantDialog(existing: person),
    );
    if (result != null) await savePerson(result);
  }

  Future<void> addPeople() async {
    final picked = await showAddPeopleSheet(context, people: widget.people);
    if (picked == null || picked.isEmpty) return;
    final list = [...widget.people];
    for (final person in picked) {
      if (!list.any((p) => p.id == person.id)) list.add(person);
    }
    await widget.store.saveParticipants(list);
    widget.onChanged();
  }

  Future<void> addFriend() async {
    final text = codeInput.text.trim();
    if (text.isEmpty) {
      setState(() => codeError = 'Enter a friend code');
      return;
    }
    setState(() {
      addingFriend = true;
      codeError = null;
    });
    try {
      final friend = await Cloud.instance.addFriendByCode(text);
      codeInput.clear();
      await syncFriends([friend]);
      if (mounted) say('${friend.name} is now your friend.');
    } catch (e) {
      codeError = Cloud.friendlyAuthError(e);
    } finally {
      if (mounted) setState(() => addingFriend = false);
    }
  }

  Future<void> remove(Participant person) async {
    final galas = await widget.store.galas();
    final paid = expensesPaidBy(galas, person.id);
    if (!mounted) return;
    var unfriend = person.hasApp;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text('Delete ${person.name.isEmpty ? 'this person' : person.name}?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('They will be removed from every gala guest list on this phone.'),
              if (paid > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'They paid for $paid expense${paid == 1 ? '' : 's'}. '
                    'Those will show as paid by you.',
                  ),
                ),
              if (person.hasApp)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: unfriend,
                  onChanged: (v) => setLocal(() => unfriend = v ?? false),
                  title: const Text('Also remove as a friend'),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Delete'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    await deleteParticipantEverywhere(widget.store, person, unfriend: unfriend);
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final cloud = Cloud.instance;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
      children: [
        const Text(
          'Your people',
          style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: -0.5),
        ),
        const SizedBox(height: 4),
        const HintText(
          'Add friends with a friend code, or just type a name for anyone '
          "who doesn't have the app.",
        ),
        const SizedBox(height: 18),
        if (!cloud.ready)
          MessageCard(cloud.initError)
        else
          StreamBuilder(
            stream: cloud.authChanges,
            initialData: cloud.user,
            builder: (context, snap) => snap.data == null
                ? const MessageCard(
                    'Sign in on the Profile tab to get your friend code and add friends.',
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const FriendCodeCard(),
                      const SizedBox(height: 12),
                      addFriendCard(),
                    ],
                  ),
          ),
        const SizedBox(height: 12),
        Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: addPeople,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  Icon(Icons.person_add_alt_1, color: context.brandColor),
                  const SizedBox(width: 10),
                  Text(
                    'Add people',
                    style: TextStyle(
                      color: context.brandColor,
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (widget.people.isEmpty)
          const MessageCard('No one here yet. Add a friend or type a name.'),
        for (final person in widget.people)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Card(
              child: ListTile(
                contentPadding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
                leading: CircleAvatar(
                  backgroundColor: context.soft,
                  child: Text(
                    person.name.isEmpty ? '?' : person.name[0].toUpperCase(),
                    style: TextStyle(
                      color: context.brandColor,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                title: Text(
                  person.name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  person.hasApp
                      ? 'Friend on Outly'
                      : (person.email.isEmpty ? 'No app' : person.email),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Edit',
                      onPressed: () => edit(person),
                      icon: const Icon(Icons.edit_outlined),
                    ),
                    IconButton(
                      tooltip: 'Delete',
                      onPressed: () => remove(person),
                      icon: const Icon(Icons.delete_outline, color: Color(0xFFE05545)),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget addFriendCard() => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Add a friend',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: codeInput,
                  textCapitalization: TextCapitalization.characters,
                  autocorrect: false,
                  decoration: InputDecoration(
                    labelText: "Friend's code",
                    hintText: 'ABC-123',
                    errorText: codeError,
                  ),
                  onSubmitted: (_) => addFriend(),
                ),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: FilledButton(
                  onPressed: addingFriend ? null : addFriend,
                  child: const Text('Add'),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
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
              HintText('Share it so friends can add you. They only see your name.'),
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
                                  'and enter my friend code: $pretty',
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
