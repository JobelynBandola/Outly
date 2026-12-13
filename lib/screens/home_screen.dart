import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../core/format.dart';
import '../models/cloud_models.dart';
import '../models/gala.dart';
import '../models/location.dart';
import '../models/participant.dart';
import '../models/weather_info.dart';
import '../services/api_service.dart';
import '../services/cloud.dart';
import '../services/people.dart';
import '../services/local_store.dart';
import '../services/reminders.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/friend_requests.dart';
import '../widgets/shared_section.dart';
import '../widgets/theme_menu.dart';
import 'calendar_page.dart';
import 'gala_detail_page.dart';
import 'gala_editor.dart';
import 'insights_screen.dart';
import 'group_page.dart';
import 'participants_page.dart';
import 'profile_page.dart';

enum _Filter { all, upcoming, past }

enum _Section { mine, shared }

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final store = LocalStore();
  final api = ApiService();
  List<Gala> galas = [];
  List<Participant> people = [];
  int tab = 0;
  bool loading = true;
  _Filter filter = _Filter.all;
  _Section section = _Section.mine;

  // Galas this user belongs to in the cloud (owned or shared with them).
  List<SharedGala> groups = [];
  StreamSubscription<User?>? authSub;
  StreamSubscription<List<SharedGala>>? groupsSub;
  final appliedRev = <String, int>{};

  @override
  void initState() {
    super.initState();
    load();
    authSub = Cloud.instance.authChanges.listen((user) {
      groupsSub?.cancel();
      groupsSub = null;
      if (user == null) {
        if (mounted) setState(() => groups = []);
        return;
      }
      // Make sure this account has a friend code (older accounts do not).
      unawaited(Cloud.instance.ensureFriendCode().catchError((Object e) {
        debugPrint('[Outly] friend code: $e');
        return '';
      }));
      groupsSub = Cloud.instance.myGroups().listen(
        (list) {
          groups = list;
          applyRemoteEdits();
        },
        onError: (Object e) => debugPrint('[Outly] groups stream: $e'),
      );
    });
  }

  @override
  void dispose() {
    authSub?.cancel();
    groupsSub?.cancel();
    super.dispose();
  }

  Future<void> load() async {
    galas = await store.galas();
    people = await store.participants();
    await loadMyName();
    if (mounted) setState(() => loading = false);
    applyRemoteEdits();
  }

  /// When an editor changes a gala you own, copy their changes into your
  /// local copy. Your own plan image and guest list are kept.
  Future<void> applyRemoteEdits() async {
    final me = Cloud.instance.uid;
    if (loading || me == null) {
      if (mounted) setState(() {});
      return;
    }
    var changed = false;
    for (final group in groups) {
      if (group.ownerId != me || group.updatedBy == me) continue;
      if (appliedRev[group.id] == group.updatedAtMs) continue;
      final index = galas.indexWhere((item) => item.id == group.id);
      if (index == -1) continue;
      appliedRev[group.id] = group.updatedAtMs;
      final local = galas[index];
      final merged = Gala.fromJson({
        ...group.data,
        'thumbnail': local.thumbnail,
        'participantIds': local.participantIds,
      });
      galas = [...galas]..[index] = merged;
      await Reminders.schedule(merged);
      changed = true;
    }
    if (changed) await store.saveGalas(galas);
    if (mounted) setState(() {});
  }

  Future<void> openShared(SharedGala shared) async {
    final me = Cloud.instance.uid;
    final canEdit = shared.canEdit(me);
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => GalaDetailPage(
          gala: shared.toGala(),
          people: <Participant>[],
          api: api,
          readOnly: !canEdit,
          shared: true,
          onSave: (updated) async {
            if (!canEdit) return false;
            await Cloud.instance.syncGala(updated);
            return true;
          },
        ),
      ),
    );
  }

  /// Pushes the plan to its group, then makes sure the friends on the guest
  /// list are in the group chat too.
  Future<void> syncToCloud(Gala gala) async {
    await Cloud.instance.syncGala(gala);
    final sent = await Cloud.instance.syncGroupPeople(
      gala,
      await store.participants(),
    );
    if (sent > 0 && mounted) {
      message(
        sent == 1
            ? 'Invite sent to 1 person.'
            : 'Invites sent to $sent people.',
      );
    }
  }

  /// Returns false if the gala couldn't be saved (e.g. date clash).
  Future<bool> saveGala(Gala gala) async {
    if (galas.any((item) => item.id != gala.id && item.overlaps(gala))) {
      message(
        'Another gala is already scheduled on ${dateRangeText(gala.date, gala.endDate)}.',
      );
      return false;
    }
    final index = galas.indexWhere((item) => item.id == gala.id);
    if (index == -1) {
      galas = [...galas, gala];
    } else {
      galas = [...galas]..[index] = gala;
    }
    await store.saveGalas(galas);
    await Reminders.schedule(gala);
    unawaited(syncToCloud(gala));
    if (mounted) setState(() {});
    return true;
  }

  Future<void> edit([Gala? gala]) async {
    final result = await Navigator.push<Gala>(
      context,
      MaterialPageRoute(
        builder: (_) => GalaEditor(gala: gala, people: people, api: api),
      ),
    );
    people = await store.participants();
    if (result != null) await saveGala(result);
    if (mounted) setState(() {});
  }

  Future<void> openDetail(Gala gala) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => GalaDetailPage(
          gala: gala,
          people: people,
          api: api,
          onSave: saveGala,
        ),
      ),
    );
    people = await store.participants();
    if (mounted) setState(() {});
  }

  /// Jumps straight to a gala's group chat (0) or live tracker (1).
  Future<void> openGroup(Gala gala, int tab) => Navigator.push<void>(
    context,
    MaterialPageRoute(
      builder: (_) => GroupPage(
        galaId: gala.id,
        title: gala.name,
        localGala: gala,
        initialTab: tab,
      ),
    ),
  );

  Future<void> deleteGala(Gala gala) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete gala?'),
        content: Text(
          '"${gala.name}" and its expenses will be removed. If it has a '
          'group, the group chat and shared locations are deleted too.',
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
    );
    if (ok != true) return;
    galas.removeWhere((item) => item.id == gala.id);
    await store.saveGalas(galas);
    await Reminders.cancel(gala.id);
    unawaited(Cloud.instance.stopGroupQuietly(gala.id));
    if (mounted) setState(() {});
  }

  void message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  bool _isUpcoming(Gala gala) =>
      daysUntil(gala.lastDay) >= 0 &&
      gala.status != 'Done';

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [context.accentDeep, context.accent],
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.explore_rounded,
                color: Colors.white,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            const Text('Outly'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Travel insights',
            icon: const Icon(Icons.insights_outlined),
            onPressed: () => Navigator.push<void>(
              context,
              MaterialPageRoute(builder: (_) => const InsightsScreen()),
            ),
          ),
          const ThemeMenuButton(),
        ],
      ),
      body: IndexedStack(
        index: tab,
        children: [
          dashboard(),
          GalaCalendarPage(
            items: calendarItems(),
            onOpen: (item) => item.shared == null
                ? openDetail(item.gala)
                : openShared(item.shared!),
          ),
          ParticipantsPage(people: people, store: store, onChanged: load),
          const ProfilePage(),
        ],
      ),
      floatingActionButton: tab <= 1
          ? FloatingActionButton.extended(
              onPressed: edit,
              backgroundColor: context.brandColor,
              foregroundColor: context.onBrand,
              elevation: 2,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              icon: const Icon(Icons.add),
              label: const Text(
                'New gala',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (index) => setState(() => tab = index),
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.event_outlined),
            selectedIcon: Icon(Icons.event),
            label: 'Galas',
          ),
          const NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            selectedIcon: Icon(Icons.calendar_month),
            label: 'Calendar',
          ),
          const NavigationDestination(
            icon: FriendRequestBadge(child: Icon(Icons.people_outline)),
            selectedIcon: FriendRequestBadge(child: Icon(Icons.people)),
            label: 'People',
          ),
          const NavigationDestination(
            icon: Icon(Icons.account_circle_outlined),
            selectedIcon: Icon(Icons.account_circle),
            label: 'Profile',
          ),
        ],
      ),
    );
  }

  /// Every gala the calendar should show: your own plus the ones other people
  /// shared with you.
  List<CalendarItem> calendarItems() {
    final me = Cloud.instance.uid;
    return [
      for (final gala in galas) CalendarItem(gala),
      for (final group in groups)
        if (me != null && group.ownerId != me)
          CalendarItem(group.toGala(), shared: group),
    ];
  }

  Widget dashboard() {
    final items = [...galas]..sort((a, b) => a.date.compareTo(b.date));
    final upcoming = items.where(_isUpcoming).toList();
    final me = Cloud.instance.uid;
    final sharedGroups = [
      for (final g in groups)
        if (me != null && g.ownerId != me) g,
    ]..sort((a, b) => a.toGala().date.compareTo(b.toGala().date));
    bool matches(Gala g) => switch (filter) {
      _Filter.all => true,
      _Filter.upcoming => _isUpcoming(g),
      _Filter.past => !_isUpcoming(g),
    };
    final shown = switch (filter) {
      _Filter.all => items,
      _Filter.upcoming => upcoming,
      _Filter.past =>
        items.where((g) => !_isUpcoming(g)).toList().reversed.toList(),
    };
    final sharedShown = [
      for (final g in sharedGroups)
        if (matches(g.toGala())) g,
    ];
    final totalGuests = galas.fold<int>(
      0,
      (total, gala) => total + gala.participantIds.length + 1,
    );
    return RefreshIndicator(
      onRefresh: load,
      color: context.brandColor,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 110),
        children: [
          hero(upcoming.isEmpty ? null : upcoming.first),
          const SizedBox(height: 14),
          Row(
            children: [
              stat(Icons.event_available_rounded, '${galas.length}', 'Galas'),
              const SizedBox(width: 10),
              stat(Icons.people_alt_outlined, '$totalGuests', 'Participants'),
            ],
          ),
          const SharedSection(),
          const SizedBox(height: 20),
          sectionTabs(sharedGroups.length),
          const SizedBox(height: 14),
          SegmentedButton<_Filter>(
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(
              selectedBackgroundColor: context.soft,
              selectedForegroundColor: context.brandColor,
              foregroundColor: context.muted,
              side: BorderSide(color: context.border),
            ),
            segments: const [
              ButtonSegment(value: _Filter.all, label: Text('All')),
              ButtonSegment(value: _Filter.upcoming, label: Text('Upcoming')),
              ButtonSegment(value: _Filter.past, label: Text('Past')),
            ],
            selected: {filter},
            onSelectionChanged: (value) => setState(() => filter = value.first),
          ),
          const SizedBox(height: 14),
          if (section == _Section.mine) ...[
            if (shown.isEmpty)
              emptyState(galas.isEmpty)
            else
              for (final gala in shown) galaCard(gala),
          ] else ...[
            if (sharedShown.isEmpty)
              sharedEmptyState(me == null, sharedGroups.isEmpty)
            else
              for (final g in sharedShown) galaCard(g.toGala(), shared: g),
          ],
        ],
      ),
    );
  }

  /// "Your galas" / "Shared with you" switcher, drawn as two tabs.
  Widget sectionTabs(int sharedCount) {
    Widget tabButton(_Section value, String label, {int count = 0}) {
      final selected = section == value;
      return Expanded(
        child: InkWell(
          onTap: () => setState(() => section = value),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: selected ? context.brandColor : Colors.transparent,
                  width: 3,
                ),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.2,
                      color: selected ? context.brandColor : context.muted,
                    ),
                  ),
                ),
                if (count > 0) ...[
                  const SizedBox(width: 6),
                  pill('$count', color: selected ? context.brandColor : context.muted),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.border)),
      ),
      child: Row(
        children: [
          tabButton(_Section.mine, 'Your galas'),
          tabButton(_Section.shared, 'Shared with you', count: sharedCount),
        ],
      ),
    );
  }

  Widget sharedEmptyState(bool signedOut, bool noneAtAll) => Card(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: context.soft, shape: BoxShape.circle),
            child: Icon(Icons.groups_2_outlined, size: 36, color: context.brandColor),
          ),
          const SizedBox(height: 14),
          Text(
            signedOut
                ? 'Sign in to see shared galas'
                : (noneAtAll ? 'Nothing shared with you yet' : 'Nothing here yet'),
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
          ),
          const SizedBox(height: 6),
          Text(
            signedOut
                ? 'Open the Profile tab to sign in. Galas friends invite you to show up here.'
                : (noneAtAll
                      ? 'When a friend invites you to their gala and you accept, it shows up here.'
                      : 'Try another filter.'),
            textAlign: TextAlign.center,
            style: TextStyle(color: context.muted, height: 1.4),
          ),
        ],
      ),
    ),
  );

  Widget heroLine(IconData icon, String text) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 17, color: Colors.white70),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white, fontSize: 14),
          ),
        ),
      ],
    ),
  );

  Widget hero(Gala? next) {
    final places = next?.places ?? const [];
    final guests = next?.participantIds.length ?? 0;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [context.accentDeep, context.accent],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: context.accentDeep.withAlpha(70),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Stack(
        children: [
          pill(
            next == null
                ? 'MAKE TIME FOR FUN'
                : whenLabel(next.date, next.endDate),
            color: Colors.white,
            background: Colors.white.withAlpha(38),
            icon: next == null ? null : Icons.schedule,
          ),
          Padding(
            padding: const EdgeInsets.all(22),
            child: next == null ? heroEmpty() : heroNext(next, places, guests),
          ),
        ],
      ),
    );
  }

  Widget heroEmpty() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      pill(
        'MAKE TIME FOR FUN',
        color: Colors.white,
        background: Colors.white.withAlpha(38),
      ),
      const SizedBox(height: 14),
      const Text(
        'Plan something\nmemorable.',
        style: TextStyle(
          color: Colors.white,
          fontSize: 30,
          height: 1.05,
          fontWeight: FontWeight.w900,
          letterSpacing: -0.6,
        ),
      ),
      const SizedBox(height: 8),
      const Text(
        'Your next great outing starts with one tap.',
        style: TextStyle(color: Colors.white70, fontSize: 14),
      ),
      const SizedBox(height: 18),
      FilledButton.icon(
        onPressed: edit,
        icon: const Icon(Icons.add_rounded, size: 19),
        label: const Text('Create a gala'),
        style: FilledButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: context.accentDeep,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        ),
      ),
    ],
  );

  /// Big "14 days" style badge on the up-next card.
  Widget heroCountdown(Gala next) {
    final until = daysUntil(next.date);
    final (big, small) = until > 0
        ? ('$until', until == 1 ? 'day to go' : 'days to go')
        : (until == 0 ? ('Today', 'is the day') : ('Now', 'happening'));
    return Container(
      constraints: const BoxConstraints(minWidth: 78),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(38),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            big,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 28,
              height: 1,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            small,
            style: const TextStyle(color: Colors.white70, fontSize: 11.5),
          ),
        ],
      ),
    );
  }

  Widget heroNext(Gala next, List<GalaLocation> places, int guests) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        pill(
          'UP NEXT',
          color: Colors.white,
          background: Colors.white.withAlpha(38),
          icon: Icons.schedule,
        ),
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                next.name,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  height: 1.1,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.5,
                ),
              ),
            ),
            const SizedBox(width: 12),
            heroCountdown(next),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
          decoration: BoxDecoration(
            color: Colors.black.withAlpha(34),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              heroLine(
                Icons.calendar_month_outlined,
                shortDateRange(next.date, next.endDate),
              ),
              if (places.isNotEmpty)
                heroLine(
                  Icons.location_on_outlined,
                  places.length == 1
                      ? shortName(places.first.name)
                      : '${shortName(places.first.name)} +${places.length - 1} more',
                ),
              heroLine(
                Icons.people_outline,
                guests == 0
                    ? 'Just you so far'
                    : '${guests + 1} participants',
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: () => openDetail(next),
            icon: const Icon(Icons.arrow_forward_rounded, size: 19),
            label: const Text('View plan'),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: context.accentDeep,
              padding: const EdgeInsets.symmetric(vertical: 13),
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: () => openGroup(next, 0),
            icon: const Icon(Icons.forum_rounded, size: 18),
            label: const Text('Chat & tracker'),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white.withAlpha(46),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 13),
            ),
          ),
        ),
      ],
    );
  }

  Widget stat(IconData icon, String value, String label) => Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
      decoration: BoxDecoration(
        color: context.soft,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: context.brandColor, size: 20),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
            ),
          ),
          Text(label, style: TextStyle(color: context.muted, fontSize: 12)),
        ],
      ),
    ),
  );

  Widget emptyState(bool noGalasAtAll) => Card(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: context.soft,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.celebration_outlined,
              size: 36,
              color: context.brandColor,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            noGalasAtAll ? 'Your next gala starts here' : 'Nothing here yet',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
          ),
          const SizedBox(height: 6),
          Text(
            noGalasAtAll
                ? 'Add a date, location, plan and people. We will suggest local shops and eateries nearby.'
                : 'Try another filter.',
            textAlign: TextAlign.center,
            style: TextStyle(color: context.muted, height: 1.4),
          ),
        ],
      ),
    ),
  );

  Widget thumbnail(Gala gala) {
    final bytes = gala.thumbnailBytes;
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        width: 78,
        height: 104,
        child: bytes == null
            ? Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [context.accentDeep, context.accent],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: const Icon(
                  Icons.celebration_outlined,
                  color: Colors.white70,
                  size: 28,
                ),
              )
            : Image.memory(
                bytes,
                cacheWidth: 240,
                fit: BoxFit.cover,
                alignment: Alignment.topCenter,
                gaplessPlayback: true,
              ),
      ),
    );
  }

  /// One gala card. Pass [shared] for a gala someone else shared with you: it
  /// looks the same, opens the shared view and has no edit/delete menu.
  Widget galaCard(Gala gala, {SharedGala? shared}) {
    final places = gala.places;
    final me = Cloud.instance.uid;
    return RepaintBoundary(
      child: Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: InkWell(
          onTap: () => shared == null ? openDetail(gala) : openShared(shared),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                thumbnail(gala),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          statusPill(gala.status),
                          const Spacer(),
                          if (shared == null)
                          SizedBox(
                            width: 32,
                            height: 28,
                            child: PopupMenuButton<String>(
                              padding: EdgeInsets.zero,
                              icon: Icon(
                                Icons.more_horiz,
                                color: context.muted,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                              onSelected: (value) async {
                                if (value == 'edit') {
                                  await edit(gala);
                                } else if (value == 'delete') {
                                  await deleteGala(gala);
                                }
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: 'edit',
                                  child: Text('Edit'),
                                ),
                                PopupMenuItem(
                                  value: 'delete',
                                  child: Text('Delete gala'),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        gala.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 18,
                          height: 1.15,
                        ),
                      ),
                      infoRow(
                        Icons.calendar_month_outlined,
                        '${dateRangeText(gala.date, gala.endDate)} · ${whenLabel(gala.date, gala.endDate)}',
                      ),
                      infoRow(
                        Icons.location_on_outlined,
                        places.isEmpty
                            ? 'Location not set'
                            : places
                                  .map((item) => shortName(item.name))
                                  .join(' · '),
                      ),
                      if (gala.weather.isNotEmpty)
                        infoRow(weatherIconFor(gala.weatherCode), gala.weather),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          if (shared == null)
                            pill(
                              '${gala.participantIds.length + 1} participant${gala.participantIds.length == 0 ? '' : 's'}',
                              color: context.muted,
                              icon: Icons.people_outline,
                            )
                          else ...[
                            pill(
                              '${shared.members.length} member${shared.members.length == 1 ? '' : 's'}',
                              color: context.muted,
                              icon: Icons.people_outline,
                            ),
                            if ((roleLabels[shared.roleOf(me)] ?? '').isNotEmpty)
                              pill(roleLabels[shared.roleOf(me)]!),
                            if ((rsvpLabels[shared.rsvpOf(me)] ?? '').isNotEmpty)
                              pill(rsvpLabels[shared.rsvpOf(me)]!),
                          ],
                          if (gala.tags.isNotEmpty) pill(gala.tags.first),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.tonalIcon(
                          onPressed: () => openGroup(gala, 0),
                          icon: const Icon(Icons.forum_rounded, size: 18),
                          label: const Text('Chat & tracker'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }
}
