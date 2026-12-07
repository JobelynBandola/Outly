import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../firebase_options.dart';
import '../models/cloud_models.dart';
import '../models/gala.dart';

/// All Firebase access lives here: sign-in, profile, galas shared with a
/// group, invites, chat and live location.
///
/// Galas stay in local storage as before. Starting a group copies a gala to
/// Firestore (`galas/{id}`) and from then on keeps it in sync.
class Cloud {
  Cloud._();
  static final instance = Cloud._();

  bool ready = false;
  String initError = '';

  FirebaseAuth get _auth => FirebaseAuth.instance;
  FirebaseFirestore get _db => FirebaseFirestore.instance;

  User? get user => ready ? _auth.currentUser : null;
  String? get uid => user?.uid;
  bool get verified => user?.emailVerified ?? false;
  String get myEmail => (user?.email ?? '').trim().toLowerCase();

  Stream<User?> get authChanges =>
      ready ? _auth.userChanges() : Stream<User?>.value(null);

  Future<void> init() async {
    if (!DefaultFirebaseOptions.isConfigured) {
      initError =
          'Firebase is not set up yet. Run "flutterfire configure" and rebuild.';
      return;
    }
    try {
      await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
      ready = true;
    } catch (e) {
      initError = 'Could not start Firebase: $e';
      debugPrint('[Outly Cloud] init failed: $e');
    }
  }

  // ---------------------------------------------------------------- auth

  Future<void> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    final cred = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final user = cred.user!;
    await user.updateDisplayName(name.trim());
    await _db.collection('users').doc(user.uid).set({
      'displayName': name.trim(),
      'email': email.trim().toLowerCase(),
      'bio': '',
      'color': avatarColors.first,
    });
    try {
      await user.sendEmailVerification();
    } catch (e) {
      debugPrint('[Outly Cloud] verification email failed: $e');
    }
  }

  Future<void> signIn(String email, String password) =>
      _auth.signInWithEmailAndPassword(email: email.trim(), password: password);

  Future<void> signOut() => _auth.signOut();

  Future<void> resetPassword(String email) =>
      _auth.sendPasswordResetEmail(email: email.trim());

  Future<void> resendVerification() async => user?.sendEmailVerification();

  /// Re-reads the account so a freshly verified email is picked up, and
  /// refreshes the token because security rules check `email_verified`.
  Future<void> refreshUser() async {
    final current = user;
    if (current == null) return;
    await current.reload();
    await _auth.currentUser?.getIdToken(true);
  }

  static String friendlyAuthError(Object e) {
    if (e is FirebaseAuthException) {
      return switch (e.code) {
        'invalid-email' => 'That email address is not valid.',
        'user-not-found' ||
        'wrong-password' ||
        'invalid-credential' => 'Wrong email or password.',
        'email-already-in-use' => 'An account with that email already exists.',
        'weak-password' => 'Choose a password with at least 6 characters.',
        'network-request-failed' => 'No connection. Check your internet.',
        'too-many-requests' => 'Too many attempts. Try again in a moment.',
        _ => e.message ?? 'Something went wrong (${e.code}).',
      };
    }
    if (e is FirebaseException && e.code == 'permission-denied') {
      return 'You do not have permission to do that.';
    }
    return 'Something went wrong: $e';
  }

  // ------------------------------------------------------------- profile

  Stream<UserProfile?> profileStream() {
    final me = user;
    if (me == null) return Stream.value(null);
    return _db.collection('users').doc(me.uid).snapshots().map(
      (doc) => UserProfile.fromDoc(me.uid, doc.data(), me.email ?? ''),
    );
  }

  Future<({String name, int color})> _identity() async {
    final me = user!;
    int color = avatarColors.first;
    String name = (me.displayName ?? '').trim();
    try {
      final doc = await _db.collection('users').doc(me.uid).get();
      final d = doc.data();
      color = (d?['color'] as num?)?.toInt() ?? color;
      if (name.isEmpty) name = d?['displayName'] as String? ?? '';
    } catch (_) {}
    if (name.isEmpty) name = (me.email ?? 'Me').split('@').first;
    return (name: name, color: color);
  }

  Future<void> updateProfile({
    required String name,
    required String bio,
    required int color,
  }) async {
    final me = user!;
    await me.updateDisplayName(name.trim());
    await _db.collection('users').doc(me.uid).set({
      'displayName': name.trim(),
      'email': myEmail,
      'bio': bio.trim(),
      'color': color,
    }, SetOptions(merge: true));
    // Keep the name and colour shown in groups up to date. Best effort.
    try {
      final groups = await _db
          .collection('galas')
          .where('memberIds', arrayContains: me.uid)
          .get();
      for (final group in groups.docs) {
        final role = (group.data()['members']?[me.uid]?['role']) as String?;
        if (role == null) continue;
        await group.reference.update({
          'members.${me.uid}': {
            'name': name.trim(),
            'color': color,
            'role': role,
          },
        });
      }
    } catch (e) {
      debugPrint('[Outly Cloud] member profile sync failed: $e');
    }
  }

  // -------------------------------------------------------------- groups

  DocumentReference<Map<String, dynamic>> _gala(String id) =>
      _db.collection('galas').doc(id);

  /// What gets stored in Firestore. The plan image is left out: it is large
  /// and each device can draw its own.
  Map<String, dynamic> _galaData(Gala gala) =>
      {...gala.toJson(), 'thumbnail': ''};

  /// Every gala the signed-in user belongs to (owned or shared with them).
  Stream<List<SharedGala>> myGroups() {
    final me = uid;
    if (me == null) return Stream.value(const []);
    return _db
        .collection('galas')
        .where('memberIds', arrayContains: me)
        .snapshots()
        .map((snap) => snap.docs.map(SharedGala.fromDoc).toList());
  }

  /// Emits null when the gala has no group yet.
  Stream<SharedGala?> group(String galaId) => _gala(
    galaId,
  ).snapshots().map((doc) => doc.exists ? SharedGala.fromDoc(doc) : null);

  Future<void> startGroup(Gala gala) async {
    final me = user!;
    final who = await _identity();
    await _gala(gala.id).set({
      'ownerId': me.uid,
      'name': gala.name,
      'data': _galaData(gala),
      'memberIds': [me.uid],
      'members': {
        me.uid: {'name': who.name, 'color': who.color, 'role': 'owner'},
      },
      'updatedBy': me.uid,
      'updatedAtMs': DateTime.now().millisecondsSinceEpoch,
    });
  }

  /// Pushes a local edit to the group. Does nothing when the gala has no
  /// group. Never throws, so it is safe to call after every save.
  Future<void> syncGala(Gala gala) async {
    final me = uid;
    if (me == null) return;
    try {
      await _gala(gala.id).update({
        'name': gala.name,
        'data': _galaData(gala),
        'updatedBy': me,
        'updatedAtMs': DateTime.now().millisecondsSinceEpoch,
      });
    } on FirebaseException catch (e) {
      // not-found / permission-denied just mean "not a shared gala".
      if (e.code != 'not-found' && e.code != 'permission-denied') {
        debugPrint('[Outly Cloud] sync failed: ${e.code}');
      }
    } catch (e) {
      debugPrint('[Outly Cloud] sync failed: $e');
    }
  }

  /// Deletes the group, its chat, locations and pending invites. Only the
  /// owner is allowed to.
  Future<void> stopGroup(String galaId) async {
    final ref = _gala(galaId);
    for (final name in const ['messages', 'locations']) {
      while (true) {
        final snap = await ref.collection(name).limit(400).get();
        if (snap.docs.isEmpty) break;
        final batch = _db.batch();
        for (final doc in snap.docs) {
          batch.delete(doc.reference);
        }
        await batch.commit();
      }
    }
    final invites = await _db
        .collection('invites')
        .where('galaId', isEqualTo: galaId)
        .where('invitedBy', isEqualTo: uid)
        .get();
    for (final doc in invites.docs) {
      await doc.reference.delete();
    }
    await ref.delete();
  }

  /// Same as [stopGroup] but never throws. Used when a local gala is deleted.
  Future<void> stopGroupQuietly(String galaId) async {
    if (uid == null) return;
    try {
      final doc = await _gala(galaId).get();
      if (doc.exists && doc.data()?['ownerId'] == uid) await stopGroup(galaId);
    } catch (e) {
      debugPrint('[Outly Cloud] stopGroup failed: $e');
    }
  }

  // ------------------------------------------------------------ members

  Future<void> setRole(String galaId, GroupMember member, String role) =>
      _gala(galaId).update({
        'members.${member.uid}': {
          'name': member.name,
          'color': member.colorValue,
          'role': role,
        },
      });

  /// Removes someone, or lets a member leave when [memberUid] is their own.
  Future<void> removeMember(String galaId, String memberUid) async {
    await _gala(galaId).update({
      'memberIds': FieldValue.arrayRemove([memberUid]),
      'members.$memberUid': FieldValue.delete(),
    });
  }

  // ------------------------------------------------------------ invites

  String _inviteId(String galaId, String email) =>
      '${galaId}_${email.trim().toLowerCase()}';

  Future<void> invite({
    required SharedGala gala,
    required String email,
    required String role,
  }) async {
    final me = user!;
    final clean = email.trim().toLowerCase();
    final who = await _identity();
    await _db.collection('invites').doc(_inviteId(gala.id, clean)).set({
      'galaId': gala.id,
      'galaName': gala.name,
      'email': clean,
      'role': role,
      'invitedBy': me.uid,
      'invitedByName': who.name,
      'createdAtMs': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Stream<List<GroupInvite>> invitesForGala(String galaId) => _db
      .collection('invites')
      .where('galaId', isEqualTo: galaId)
      .where('invitedBy', isEqualTo: uid)
      .snapshots()
      .map((snap) => snap.docs.map(GroupInvite.fromDoc).toList());

  /// Invitations sent to the signed-in user's (verified) email address.
  Stream<List<GroupInvite>> myInvites() {
    if (user == null || !verified || myEmail.isEmpty) {
      return Stream.value(const []);
    }
    return _db
        .collection('invites')
        .where('email', isEqualTo: myEmail)
        .snapshots()
        .map((snap) => snap.docs.map(GroupInvite.fromDoc).toList());
  }

  Future<void> cancelInvite(GroupInvite invite) =>
      _db.collection('invites').doc(invite.id).delete();

  Future<void> acceptInvite(GroupInvite invite) async {
    final me = user!;
    final who = await _identity();
    final batch = _db.batch();
    batch.update(_gala(invite.galaId), {
      'memberIds': FieldValue.arrayUnion([me.uid]),
      'members.${me.uid}': {
        'name': who.name,
        'color': who.color,
        'role': invite.role,
      },
    });
    batch.delete(_db.collection('invites').doc(invite.id));
    await batch.commit();
  }

  // --------------------------------------------------------------- chat

  CollectionReference<Map<String, dynamic>> _messages(String galaId) =>
      _gala(galaId).collection('messages');

  Stream<List<ChatMessage>> messages(String galaId) => _messages(galaId)
      .orderBy('createdAt', descending: true)
      .limit(200)
      .snapshots()
      .map((snap) => snap.docs.map(ChatMessage.fromDoc).toList());

  Future<void> sendMessage(String galaId, String text) async {
    final me = user!;
    final who = await _identity();
    await _messages(galaId).add({
      'senderId': me.uid,
      'senderName': who.name,
      'text': text.trim(),
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deleteMessage(String galaId, ChatMessage message) =>
      _messages(galaId).doc(message.id).delete();

  // ----------------------------------------------------------- location

  CollectionReference<Map<String, dynamic>> _locations(String galaId) =>
      _gala(galaId).collection('locations');

  Stream<List<SharedLocation>> locations(String galaId) => _locations(
    galaId,
  ).snapshots().map((snap) => snap.docs.map(SharedLocation.fromDoc).toList());

  Future<({String name, int color})> identity() => _identity();

  Future<void> publishLocation(
    String galaId, {
    required String name,
    required int color,
    required double latitude,
    required double longitude,
  }) => _locations(galaId).doc(uid).set({
    'name': name,
    'color': color,
    'lat': latitude,
    'lng': longitude,
    'updatedAt': FieldValue.serverTimestamp(),
  });

  Future<void> stopSharingLocation(String galaId) async {
    final me = uid;
    if (me == null) return;
    try {
      await _locations(galaId).doc(me).delete();
    } catch (e) {
      debugPrint('[Outly Cloud] stop sharing failed: $e');
    }
  }
}
