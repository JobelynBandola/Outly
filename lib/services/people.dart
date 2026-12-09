import '../core/constants.dart';
import '../models/expense.dart';
import '../models/gala.dart';
import '../models/participant.dart';
import 'cloud.dart';
import 'local_store.dart';

/// How many expenses [person] paid for across [galas]. Used to warn before
/// deleting someone.
int expensesPaidBy(List<Gala> galas, String personId) => galas.fold<int>(
  0,
  (sum, gala) => sum + gala.expenses.where((e) => e.paidBy == personId).length,
);

/// Takes [personId] out of one gala: the guest list and every expense.
///
/// An expense they paid is shown as paid by the host, and an expense that
/// was split only with them is dropped, so no balance points at someone who
/// is no longer there.
Gala withoutParticipant(Gala gala, String personId) {
  final expenses = <Expense>[];
  for (final e in gala.expenses) {
    final split = e.splitWith.where((id) => id != personId).toList();
    if (split.isEmpty) continue;
    expenses.add(
      Expense(
        id: e.id,
        title: e.title,
        amount: e.amount,
        paidBy: e.paidBy == personId ? hostId : e.paidBy,
        splitWith: split,
      ),
    );
  }
  return gala.copyWith(
    participantIds: gala.participantIds.where((id) => id != personId).toList(),
    expenses: expenses,
  );
}

/// Deletes a person from "Your people" and from every gala on this phone.
/// With [unfriend] a friend with the app is also removed from the friends
/// list. Returns the updated galas so callers can keep their own copy.
Future<List<Gala>> deleteParticipantEverywhere(
  LocalStore store,
  Participant person, {
  bool unfriend = false,
}) async {
  final people = await store.participants();
  people.removeWhere((p) => p.id == person.id);
  await store.saveParticipants(people);

  final galas = [
    for (final gala in await store.galas())
      if (gala.participantIds.contains(person.id) ||
          gala.expenses.any(
            (e) => e.paidBy == person.id || e.splitWith.contains(person.id),
          ))
        withoutParticipant(gala, person.id)
      else
        gala,
  ];
  await store.saveGalas(galas);

  if (unfriend && person.hasApp) {
    try {
      await Cloud.instance.removeFriend(person.uid);
    } catch (_) {}
  }
  return galas;
}

/// Finds (or creates) the local person that stands for [friend], so a friend
/// can be ticked into a gala like anyone else.
Participant participantForFriend(List<Participant> people, String uid, String name) {
  for (final p in people) {
    if (p.uid == uid) return p;
  }
  return Participant(name: name, email: '', uid: uid);
}

/// Your own name as shown in participant lists. Filled in by [loadMyName].
String myName = 'You';

Future<void> loadMyName() async {
  try {
    if (Cloud.instance.ready && Cloud.instance.user != null) {
      final who = await Cloud.instance.identity();
      if (who.name.trim().isNotEmpty) myName = who.name.trim();
    }
  } catch (_) {}
}

/// You, as a participant of every gala you host. Never stored in the people
/// list; it uses [hostId] so expenses can be paid by and split with you.
Participant selfParticipant() =>
    Participant(id: hostId, name: myName, email: '');
