import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:share_plus/share_plus.dart';

import '../core/capture.dart';
import '../core/constants.dart';
import '../core/format.dart';
import '../core/links.dart';
import '../core/schedule.dart';
import '../models/gala.dart';
import '../models/location.dart';
import '../models/participant.dart';
import '../models/weather_info.dart';
import '../services/api_service.dart';
import '../services/local_store.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/nearby_section.dart';
import '../services/people.dart';
import '../widgets/add_people_sheet.dart';
import '../widgets/plan_card.dart';
import 'pin_picker_page.dart';

class GalaEditor extends StatefulWidget {
  const GalaEditor({
    super.key,
    this.gala,
    required this.people,
    required this.api,
  });
  final Gala? gala;
  final List<Participant> people;
  final ApiService api;
  @override
  State<GalaEditor> createState() => _GalaEditorState();
}

class _GalaEditorState extends State<GalaEditor> {
  late final TextEditingController name, location, plan, tagInput;
  late DateTime date;

  /// Last day of a multi-day outing, or null for a single day.
  DateTime? endDate;
  String status = 'Planning';
  double lat = 0, lon = 0;
  List<LocationSuggestion> suggestions = [];
  final locations = <GalaLocation>[];
  int activeLocation = 0;
  final tags = <String>[];
  Timer? suggestionTimer;
  final planBoundaryKey = GlobalKey();
  final selected = <String>{};
  late List<Participant> peopleList;
  bool busy = false;
  bool saving = false;

  // Weather for the chosen date at the active location.
  WeatherInfo? weather;
  String weatherText = '';
  int weatherCode = -1;
  String? weatherNote;
  bool weatherBusy = false;
  int weatherRequest = 0;

  String thumbnail = '';
  int planColor = 0;

  @override
  void initState() {
    super.initState();
    final gala = widget.gala;
    name = TextEditingController(text: gala?.name);
    location = TextEditingController(text: gala?.location);
    plan = TextEditingController(text: gala?.plan);
    tagInput = TextEditingController();
    date = gala?.date ?? DateTime.now().add(const Duration(days: 1));
    endDate = gala?.endDate;
    status = gala?.status ?? 'Planning';
    lat = gala?.latitude ?? 0;
    lon = gala?.longitude ?? 0;
    weatherText = gala?.weather ?? '';
    weatherCode = gala?.weatherCode ?? -1;
    thumbnail = gala?.thumbnail ?? '';
    planColor = gala?.planColor ?? 0;
    locations.addAll(sortStops(gala?.locations ?? const [], date));
    if (locations.isEmpty && lat != 0 && lon != 0) {
      locations.add(
        GalaLocation(name: gala?.location ?? '', latitude: lat, longitude: lon),
      );
    }
    if (locations.isNotEmpty) {
      // Keep the primary location the gala was saved with.
      final saved = locations.indexWhere(
        (stop) =>
            (stop.latitude - lat).abs() < 0.0001 &&
            (stop.longitude - lon).abs() < 0.0001,
      );
      activeLocation = saved < 0 ? 0 : saved;
      lat = locations[activeLocation].latitude;
      lon = locations[activeLocation].longitude;
      if (location.text.trim().isEmpty) {
        location.text = locations[activeLocation].name;
      }
    }
    tags.addAll(gala?.tags ?? const []);
    selected.addAll(gala?.participantIds ?? []);
    peopleList = [...widget.people];
    loadMyName().then((_) {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) loadWeather();
    });
  }

  Timer? _previewTimer;

  /// The plan image preview only needs to catch up once typing pauses.
  void refreshPreviewSoon() {
    _previewTimer?.cancel();
    _previewTimer = Timer(const Duration(milliseconds: 300), () {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _previewTimer?.cancel();
    name.dispose();
    location.dispose();
    plan.dispose();
    tagInput.dispose();
    suggestionTimer?.cancel();
    super.dispose();
  }

  /// Opens the add-people sheet: pick friends who use Outly, or type a name
  /// for someone who does not have the app.
  Future<void> addParticipantDirectly() async {
    final picked = await showAddPeopleSheet(context, people: peopleList);
    if (picked == null || picked.isEmpty) return;
    for (final result in picked) {
      final index = peopleList.indexWhere((person) => person.id == result.id);
      if (index == -1) {
        peopleList.add(result);
      } else {
        peopleList[index] = result;
      }
    }
    await LocalStore().saveParticipants(peopleList);
    setState(() {
      selected.addAll(picked.map((person) => person.id));
    });
  }

  /// Deletes someone from your people list entirely (every gala on this phone).
  /// The gala being edited is updated through the ticked list, so the edit
  /// screen's own copy is cleaned too.
  final deletedPeople = <String>{};

  /// Asks before a swiped-away person is deleted for good.
  Future<bool> confirmDeletePerson(Participant person) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Delete ${person.name.isEmpty ? 'this person' : person.name}?'),
        content: const Text(
          'They will be removed from every gala participant list on this phone, '
          'and any expenses split with them.',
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
    return ok == true;
  }

  Future<void> deletePerson(Participant person) async {
    // Leave the list first so the swiped row is gone right away.
    setState(() {
      deletedPeople.add(person.id);
      peopleList.removeWhere((p) => p.id == person.id);
      selected.remove(person.id);
    });
    await deleteParticipantEverywhere(LocalStore(), person);
  }

  /// Names of the participants ticked in the participant list, for the plan image.
  List<String> get guestNames => [
    myName,
    for (final person in peopleList)
      if (selected.contains(person.id) && person.name.trim().isNotEmpty)
        person.name.trim(),
  ];

  // ----- Date / weather -----

  int get dayCount {
    final end = endDate;
    if (end == null) return 1;
    final days = DateTime.utc(end.year, end.month, end.day)
            .difference(DateTime.utc(date.year, date.month, date.day))
            .inDays +
        1;
    return days < 1 ? 1 : days;
  }

  bool get multiDay => dayCount > 1;

  Future<void> pickDates() async {
    final start = DateTime(date.year, date.month, date.day);
    final end = endDate == null || endDate!.isBefore(start) ? start : endDate!;
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 730)),
      initialDateRange: DateTimeRange(start: start, end: end),
      helpText: 'Pick the dates. Tap one day twice for a single-day outing.',
    );
    if (picked == null) return;
    final oldStart = date;
    setState(() {
      date = picked.start;
      endDate = sameDay(picked.start, picked.end) ? null : picked.end;
      // Keep each stop on the same day number (Day 1, Day 2...) when the
      // dates move, and pull stops back in if the outing got shorter.
      for (var i = 0; i < locations.length; i++) {
        final day = stopDay(locations[i], oldStart);
        final newDay = day >= dayCount ? dayCount - 1 : day;
        locations[i] = locations[i].copyWith(
          date: newDay == 0 ? '' : ymd(addDays(date, newDay)),
        );
      }
      resort(locations.isEmpty ? null : locations[activeLocation]);
    });
    loadWeather();
  }

  /// Sorts the stops by day, then time, and keeps [focus] as the selected one.
  void resort(GalaLocation? focus) {
    final sorted = sortStops(locations, date);
    locations
      ..clear()
      ..addAll(sorted);
    final index = focus == null
        ? -1
        : locations.indexWhere((stop) => identical(stop, focus));
    activeLocation = index < 0 ? 0 : index;
  }

  /// Replaces the stop at [index] and re-sorts, keeping the selection.
  void updateStop(int index, GalaLocation updated) {
    setState(() {
      final focus = index == activeLocation
          ? updated
          : (activeLocation < locations.length
                ? locations[activeLocation]
                : null);
      locations[index] = updated;
      resort(focus);
    });
  }

  Future<void> loadWeather() async {
    final request = ++weatherRequest;
    if (lat == 0 || lon == 0) {
      setState(() {
        weather = null;
        weatherText = '';
        weatherCode = -1;
        weatherNote = 'Add a location to see the forecast.';
        weatherBusy = false;
      });
      return;
    }
    setState(() {
      weatherBusy = true;
      weatherNote = null;
    });
    try {
      final result = await widget.api.fetchWeather(lat, lon, date);
      if (!mounted || request != weatherRequest) return;
      setState(() {
        weather = result;
        weatherText = result?.summary ?? '';
        weatherCode = result?.code ?? -1;
        weatherNote = result == null
            ? 'Forecasts reach 16 days ahead. Check back closer to the date.'
            : null;
        weatherBusy = false;
      });
    } catch (_) {
      if (!mounted || request != weatherRequest) return;
      setState(() {
        weatherBusy = false;
        weatherNote = 'Weather unavailable right now. Tap refresh to retry.';
      });
    }
  }

  // ----- Locations -----

  Future<void> geocode() async {
    final query = location.text.trim();
    if (query.isEmpty) return;
    setState(() => busy = true);
    try {
      final results = await widget.api.searchLocations(query);
      if (!mounted) return;
      if (results.isNotEmpty) {
        addLocation(
          results.first.name,
          results.first.latitude,
          results.first.longitude,
          website: results.first.website,
        );
      }
      setState(() {
        suggestions = results;
        busy = false;
      });
      if (results.isEmpty) message('Location not found.');
    } catch (e) {
      if (!mounted) return;
      setState(() => busy = false);
      message('Location search failed: $e');
    }
  }

  void addLocation(
    String name,
    double latitude,
    double longitude, {
    bool local = false,
    bool keepAnchor = false,
    String website = '',
  }) {
    if (latitude == 0 ||
        longitude == 0 ||
        locations.any(
          (item) =>
              item.name == name &&
              item.latitude == latitude &&
              item.longitude == longitude,
        )) {
      return;
    }
    final hadStops = locations.isNotEmpty;
    setState(() {
      final previous = activeLocation < locations.length
          ? locations[activeLocation]
          : null;
      // New stops land on the same day as the selected stop.
      final stop = GalaLocation(
        name: name,
        latitude: latitude,
        longitude: longitude,
        local: local,
        date: previous?.date ?? '',
        website: website,
      );
      locations.add(stop);
      // Nearby suggestions are extra stops: the weather and the nearby
      // search stay anchored to the selected stop.
      final anchored = keepAnchor && previous != null;
      resort(anchored ? previous : stop);
      if (!anchored) {
        location.clear();
        lat = latitude;
        lon = longitude;
      }
    });
    if (!(keepAnchor && hadStops)) loadWeather();
  }

  void selectLocation(int index) {
    final selectedLocation = locations[index];
    setState(() {
      activeLocation = index;
      location.text = selectedLocation.name;
      lat = selectedLocation.latitude;
      lon = selectedLocation.longitude;
    });
    loadWeather();
  }

  void removeLocation(int index) {
    setState(() {
      locations.removeAt(index);
      if (locations.isEmpty) {
        activeLocation = 0;
        lat = 0;
        lon = 0;
      } else {
        activeLocation = activeLocation >= locations.length
            ? locations.length - 1
            : activeLocation;
        final selectedLocation = locations[activeLocation];
        location.text = selectedLocation.name;
        lat = selectedLocation.latitude;
        lon = selectedLocation.longitude;
      }
    });
    loadWeather();
  }

  /// Tapping a stop lists what can be done with it, with plain labels.
  Future<void> showStopActions(int index) async {
    final place = locations[index];
    final isPrimary = index == activeLocation;
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  shortName(place.name),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
            if (!isPrimary)
              ListTile(
                leading: const Icon(Icons.star_outline_rounded),
                title: const Text('Make primary'),
                subtitle: const Text('Used for weather and nearby spots'),
                onTap: () => Navigator.pop(sheetContext, 'primary'),
              ),
            ListTile(
              leading: const Icon(Icons.access_time),
              title: Text(multiDay ? 'Set time and day' : 'Set time'),
              onTap: () => Navigator.pop(sheetContext, 'when'),
            ),
            ListTile(
              leading: const Icon(Icons.public_outlined),
              title: const Text('View website'),
              onTap: () => Navigator.pop(sheetContext, 'web'),
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Rename'),
              onTap: () => Navigator.pop(sheetContext, 'rename'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Color(0xFFE05545)),
              title: const Text(
                'Remove',
                style: TextStyle(color: Color(0xFFE05545)),
              ),
              onTap: () => Navigator.pop(sheetContext, 'remove'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'primary':
        selectLocation(index);
      case 'when':
        await editWhen(index);
      case 'web':
        await openPlacePage(
          context,
          api: widget.api,
          name: place.name,
          latitude: place.latitude,
          longitude: place.longitude,
          website: place.website,
        );
      case 'rename':
        await renameLocation(index);
      case 'remove':
        removeLocation(index);
    }
  }

  Future<void> renameLocation(int index) async {
    final old = locations[index];
    final controller = TextEditingController(text: old.name);
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Rename location'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (result == null || result.isEmpty || !mounted) return;
    setState(() {
      locations[index] = old.copyWith(name: result);
      if (location.text == old.name) location.text = result;
    });
  }

  /// One dialog for a stop's time and day.
  Future<void> editWhen(int index) async {
    final old = locations[index];
    var time = parseTime(old.time);
    var day = stopDay(old, date);
    if (day >= dayCount) day = dayCount - 1;

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text(shortName(old.name), maxLines: 2),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (multiDay) ...[
                  DropdownButtonFormField<int>(
                    initialValue: day,
                    decoration: const InputDecoration(
                      labelText: 'Day',
                      prefixIcon: Icon(Icons.event_outlined),
                    ),
                    items: [
                      for (var i = 0; i < dayCount; i++)
                        DropdownMenuItem(value: i, child: Text(dayLabel(i, date))),
                    ],
                    onChanged: (value) => setLocal(() => day = value ?? day),
                  ),
                  const SizedBox(height: 12),
                ],
                InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () async {
                    final picked = await showTimePicker(
                      context: context,
                      initialTime:
                          time ?? const TimeOfDay(hour: 18, minute: 0),
                    );
                    if (picked != null) setLocal(() => time = picked);
                  },
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: 'Time',
                      prefixIcon: const Icon(Icons.access_time),
                      suffixIcon: time == null
                          ? null
                          : IconButton(
                              tooltip: 'Clear time',
                              icon: const Icon(Icons.close),
                              onPressed: () => setLocal(() => time = null),
                            ),
                    ),
                    child: Text(
                      time == null
                          ? 'No time set'
                          : timeLabel(formatTime(time!)),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (saved != true || !mounted) return;
    updateStop(
      index,
      old.copyWith(
        time: time == null ? '' : formatTime(time!),
        date: day == 0 ? '' : ymd(addDays(date, day)),
      ),
    );
  }

  Future<void> openPinMap() async {
    final picked = await Navigator.push<GalaLocation>(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) =>
            PinPickerPage(existing: List.of(locations), api: widget.api),
      ),
    );
    if (picked != null) {
      addLocation(picked.name, picked.latitude, picked.longitude);
    }
  }

  // ----- Tags -----

  bool hasTag(String tag) =>
      tags.any((item) => item.toLowerCase() == tag.toLowerCase());

  void toggleTag(String tag) {
    setState(() {
      if (hasTag(tag)) {
        tags.removeWhere((item) => item.toLowerCase() == tag.toLowerCase());
      } else if (tags.length < 12) {
        tags.add(tag);
      }
    });
  }

  void addTag() {
    setState(() {
      for (final raw in tagInput.text.split(',')) {
        var tag = raw.trim().replaceAll(RegExp(r'^#+'), '').trim();
        if (tag.isEmpty) continue;
        if (tag.length > 24) tag = tag.substring(0, 24);
        if (tags.length >= 12) break;
        if (hasTag(tag)) continue;
        tags.add(tag);
      }
      tagInput.clear();
    });
  }

  // ----- Plan image -----

  Future<void> exportPlan() async {
    try {
      final bytes = await capturePng(planBoundaryKey, width: 1080);
      if (bytes == null) {
        message('Unable to create the plan image.');
        return;
      }
      await SharePlus.instance.share(
        ShareParams(
          text: 'Outly plan: ${name.text.trim()}',
          files: [
            XFile.fromData(
              bytes,
              mimeType: 'image/png',
              name: planFileName(name.text),
            ),
          ],
        ),
      );
    } on Exception {
      message('Unable to export the plan image.');
    }
  }

  Future<void> downloadPlan() async {
    try {
      final bytes = await capturePng(planBoundaryKey, width: 1080);
      if (bytes == null) {
        message('Unable to create the plan image.');
        return;
      }
      await Gal.putImageBytes(bytes, album: 'Outly');
      message('Image saved to your gallery.');
    } on Exception {
      message('Unable to save the plan image. Check gallery permissions.');
    }
  }

  Future<void> save() async {
    if (name.text.trim().isEmpty) {
      message('Give your gala a name first.');
      return;
    }
    setState(() => saving = true);
    var thumb = thumbnail;
    try {
      final bytes = await capturePng(planBoundaryKey, width: 320);
      if (bytes != null) thumb = base64Encode(bytes);
    } on Exception {
      // Keep the previous thumbnail if capturing fails.
    }
    if (!mounted) return;
    var result = Gala(
        id: widget.gala?.id,
        name: name.text.trim(),
        date: date,
        endDate: endDate,
        location: location.text.trim(),
        locations: sortStops(locations, date),
        latitude: lat,
        longitude: lon,
        status: status,
        plan: plan.text.trim(),
        tags: tags.toList(),
        weather: weatherText,
        weatherCode: weatherCode,
        thumbnail: thumb,
        planColor: planColor,
        participantIds: selected.toList(),
        // Expenses are carried over, minus anyone deleted in this editor.
        expenses: widget.gala?.expenses ?? const [],
      );
    for (final id in deletedPeople) {
      result = withoutParticipant(result, id);
    }
    Navigator.pop(context, result);
  }

  void message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  // ----- Build -----

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.gala == null ? 'New gala' : 'Edit gala'),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: FilledButton(
            onPressed: saving ? null : save,
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            ),
            child: saving
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: context.onBrand,
                    ),
                  )
                : const Text('Save'),
          ),
        ),
      ],
    ),
    // A plain scroll view (not a lazy ListView) keeps the plan card built
    // at all times, so it can always be captured for the thumbnail.
    body: SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          section('Gala details', [
            TextField(
              controller: name,
              onChanged: (_) => refreshPreviewSoon(),
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Gala name',
                prefixIcon: Icon(Icons.celebration_outlined),
              ),
            ),
            const SizedBox(height: 12),
            InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: pickDates,
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: multiDay ? 'Dates · $dayCount days' : 'Date',
                  prefixIcon: const Icon(Icons.calendar_today_outlined),
                  suffixIcon: const Icon(Icons.edit_calendar_outlined),
                ),
                child: Text(dateRangeText(date, endDate)),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: status,
              decoration: const InputDecoration(labelText: 'Status'),
              items: galaStatuses
                  .map(
                    (item) => DropdownMenuItem(value: item, child: Text(item)),
                  )
                  .toList(),
              onChanged: (value) => setState(() => status = value ?? status),
            ),
          ]),
          section('Type of outing', [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ...suggestedTags.map(
                  (tag) => FilterChip(
                    label: Text(tag),
                    selected: hasTag(tag),
                    onSelected: (_) => toggleTag(tag),
                  ),
                ),
                ...tags
                    .where(
                      (tag) => !suggestedTags.any(
                        (item) => item.toLowerCase() == tag.toLowerCase(),
                      ),
                    )
                    .map(
                      (tag) => InputChip(
                        label: Text(tag),
                        selected: true,
                        showCheckmark: false,
                        onDeleted: () => setState(() => tags.remove(tag)),
                      ),
                    ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: tagInput,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => addTag(),
                    decoration: const InputDecoration(
                      labelText: 'Add your own',
                      hintText: 'e.g. Bar crawl, Picnic',
                      prefixIcon: Icon(Icons.sell_outlined),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: addTag,
                  icon: const Icon(Icons.add),
                  tooltip: 'Add tag',
                ),
              ],
            ),
          ]),
          section('Locations', [
            TextField(
              controller: location,
              decoration: InputDecoration(
                labelText: 'Meeting location',
                prefixIcon: const Icon(Icons.location_on_outlined),
                suffixIcon: IconButton(
                  onPressed: busy ? null : geocode,
                  icon: const Icon(Icons.search),
                ),
              ),
              onChanged: (value) {
                suggestionTimer?.cancel();
                if (value.trim().length < 3) {
                  setState(() => suggestions = []);
                  return;
                }
                suggestionTimer = Timer(
                  const Duration(milliseconds: 800),
                  () async {
                    try {
                      final results = await widget.api.searchLocations(
                        value.trim(),
                      );
                      if (mounted && location.text.trim() == value.trim()) {
                        setState(() => suggestions = results);
                      }
                    } on Exception {
                      if (mounted) {
                        setState(() => suggestions = []);
                      }
                    }
                  },
                );
              },
            ),
            if (suggestions.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Card(
                  child: Column(
                    children: suggestions
                        .map(
                          (suggestion) => ListTile(
                            dense: true,
                            leading: Icon(
                              Icons.location_on_outlined,
                              color: context.brandColor,
                            ),
                            title: Text(
                              suggestion.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onTap: () {
                              addLocation(
                                suggestion.name,
                                suggestion.latitude,
                                suggestion.longitude,
                                website: suggestion.website,
                              );
                              setState(() => suggestions = []);
                            },
                          ),
                        )
                        .toList(),
                  ),
                ),
              ),
            const SizedBox(height: 10),
            if (locations.isNotEmpty)
              Card(
                color: context.soft,
                child: Column(
                  children: locations.asMap().entries.map((entry) {
                    final index = entry.key;
                    final place = entry.value;
                    final primary = activeLocation == index;
                    return ListTile(
                      dense: true,
                      leading: CircleAvatar(
                        backgroundColor: context.brandColor,
                        foregroundColor: context.onBrand,
                        child: Text('${index + 1}'),
                      ),
                      title: Row(
                        children: [
                          Flexible(
                            child: Text(
                              place.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (primary)
                            Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: Icon(
                                Icons.star_rounded,
                                size: 16,
                                color: context.brandColor,
                              ),
                            ),
                        ],
                      ),
                      subtitle: Text(
                        [
                          if (primary) 'Primary',
                          if (multiDay) dayLabel(stopDay(place, date), date),
                          place.time.isEmpty
                              ? 'No time set'
                              : timeLabel(place.time),
                        ].join(' · '),
                      ),
                      trailing: Icon(Icons.more_horiz, color: context.muted),
                      // One clear action: tap a stop to choose what to do.
                      onTap: () => showStopActions(index),
                    );
                  }).toList(),
                ),
              ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: openPinMap,
              icon: const Icon(Icons.pin_drop_outlined),
              label: const Text('Pin a location on the map'),
            ),
            if (busy) const LinearProgressIndicator(),
          ]),
          section('Weather', [weatherCard()]),
          section('Nearby local spots', [
            NearbySection(
              api: widget.api,
              places: locations,
              primaryIndex: activeLocation,
              onAdd: (place) => addLocation(
                place.name,
                place.latitude,
                place.longitude,
                local: !place.isChain,
                keepAnchor: true,
                website: place.website,
              ),
              isAdded: (place) => locations.any(
                (item) =>
                    item.name == place.name &&
                    (item.latitude - place.latitude).abs() < 0.0001 &&
                    (item.longitude - place.longitude).abs() < 0.0001,
              ),
            ),
          ], icon: Icons.storefront_outlined),
          section('Plan', [
            TextField(
              controller: plan,
              minLines: 3,
              maxLines: 5,
              onChanged: (_) => refreshPreviewSoon(),
              decoration: const InputDecoration(
                labelText: 'What is the plan?',
                alignLabelWithHint: true,
              ),
            ),
          ]),
          section('Participants', [
            Row(
              children: [
                Expanded(
                  child: HintText(
                    peopleList.isEmpty
                        ? 'No participants yet. Add a friend or type a name.'
                        : 'Select participants or add new ones:',
                  ),
                ),
                TextButton.icon(
                  onPressed: addParticipantDirectly,
                  icon: const Icon(Icons.person_add_alt_1, size: 18),
                  label: const Text('Add participants'),
                  style: TextButton.styleFrom(
                    foregroundColor: context.brandColor,
                    textStyle: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: true,
              onChanged: null,
              title: Text('$myName (you)'),
              subtitle: const Text('Host'),
            ),
            for (final person in peopleList)
              Dismissible(
                key: ValueKey('person-${person.id}'),
                direction: DismissDirection.endToStart,
                background: const SwipeDeleteBackground(),
                confirmDismiss: (_) => confirmDeletePerson(person),
                onDismissed: (_) => deletePerson(person),
                child: CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: selected.contains(person.id),
                  title: Text(person.name.isEmpty ? 'Unnamed' : person.name),
                  subtitle: person.hasApp
                      ? const Text('Friend on Outly')
                      : (person.email.isEmpty ? const Text('Not on Outly') : Text(person.email)),
                  onChanged: (value) => setState(
                    () => value == true
                        ? selected.add(person.id)
                        : selected.remove(person.id),
                  ),
                ),
              ),
          ]),
          section('Plan image', [
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: RepaintBoundary(
                key: planBoundaryKey,
                child: PlanCard(
                  name: name.text,
                  date: date,
                  endDate: endDate,
                  guests: guestNames,
                  locations: locations,
                  tags: tags,
                  plan: plan.text,
                  weatherText: weatherText,
                  weatherCode: weatherCode,
                  background: planColor,
                  status: status,
                ),
              ),
            ),
            const SizedBox(height: 12),
            PlanBackgroundPicker(
              value: planColor,
              onChanged: (value) => setState(() => planColor = value),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: exportPlan,
                    icon: const Icon(Icons.share_outlined),
                    label: const Text('Share image'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: downloadPlan,
                    icon: const Icon(Icons.download_outlined),
                    label: const Text('Download'),
                  ),
                ),
              ],
            ),
          ]),
        ],
      ),
    ),
  );

  Widget weatherCard() {
    final forecast = weather;
    final place = activeLocation < locations.length
        ? locations[activeLocation].name
        : '';
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 6, 12),
        child: Row(
          children: [
            Icon(
              forecast?.icon ?? Icons.cloud_outlined,
              color: context.brandColor,
              size: 32,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: weatherBusy
                  ? const Text('Checking the forecast…')
                  : forecast != null
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          forecast.label,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          forecast.rainChance == null
                              ? forecast.range
                              : '${forecast.range} · ${forecast.rainChance}% rain',
                        ),
                        if (place.isNotEmpty)
                          Text(
                            'For ${shortName(place)} on ${dateText(date)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: context.muted, fontSize: 12),
                          ),
                      ],
                    )
                  : Text(
                      weatherNote ??
                          (weatherText.isEmpty
                              ? 'No forecast yet.'
                              : weatherText),
                      style: TextStyle(color: context.muted),
                    ),
            ),
            IconButton(
              tooltip: 'Refresh weather',
              onPressed: weatherBusy ? null : loadWeather,
              icon: Icon(Icons.refresh, color: context.brandColor),
            ),
          ],
        ),
      ),
    );
  }
}
