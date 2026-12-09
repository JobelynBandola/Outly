import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/geo.dart';
import '../core/links.dart';
import '../models/location.dart';
import '../models/nearby_place.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import 'common.dart';

/// SDG 8 (Decent work and economic growth): suggests pasalubong shops,
/// restaurants, cafes and more around the first stop, and by default hides
/// chains so spending goes to independent local businesses.
class NearbySection extends StatefulWidget {
  const NearbySection({
    super.key,
    required this.api,
    required this.places,
    required this.primaryIndex,
    required this.onAdd,
    required this.isAdded,
  });

  final ApiService api;

  /// The gala's stops. Nearby spots are searched around one of them.
  final List<GalaLocation> places;

  /// Which stop is the primary one; it is searched first.
  final int primaryIndex;
  final ValueChanged<NearbyPlace> onAdd;
  final bool Function(NearbyPlace) isAdded;

  @override
  State<NearbySection> createState() => _NearbySectionState();
}

class _NearbySectionState extends State<NearbySection> {
  /// Height of the results window; the list scrolls inside it.
  static const _windowHeight = 340.0;

  PlaceCategory category = PlaceCategory.pasalubong;
  bool localOnly = true;
  bool loading = false;
  String? error;
  final cache = <PlaceCategory, List<NearbyPlace>>{};
  int request = 0;

  // A stop picked here instead of the primary one (matched by coordinates,
  // because stops get re-sorted).
  double? chosenLat;
  double? chosenLon;
  double fetchedLat = 0;
  double fetchedLon = 0;

  GalaLocation? get origin {
    final places = widget.places;
    if (places.isEmpty) return null;
    if (chosenLat != null && chosenLon != null) {
      for (final place in places) {
        if (place.latitude == chosenLat && place.longitude == chosenLon) {
          return place;
        }
      }
    }
    return places[widget.primaryIndex.clamp(0, places.length - 1).toInt()];
  }

  double get latitude => origin?.latitude ?? 0;
  double get longitude => origin?.longitude ?? 0;
  bool get hasOrigin => latitude != 0 && longitude != 0;

  @override
  void initState() {
    super.initState();
    fetchedLat = latitude;
    fetchedLon = longitude;
    if (hasOrigin) {
      loading = true;
      fetch(category);
    }
  }

  @override
  void didUpdateWidget(NearbySection old) {
    super.didUpdateWidget(old);
    // A new primary stop takes over from any stop picked here.
    if (old.places.isNotEmpty) {
      final oldPrimary =
          old.places[old.primaryIndex.clamp(0, old.places.length - 1).toInt()];
      final newPrimary = origin == null
          ? null
          : widget.places[widget.primaryIndex
                .clamp(0, widget.places.length - 1)
                .toInt()];
      if (newPrimary == null ||
          newPrimary.latitude != oldPrimary.latitude ||
          newPrimary.longitude != oldPrimary.longitude) {
        chosenLat = null;
        chosenLon = null;
      }
    }
    if (latitude == fetchedLat && longitude == fetchedLon) return;
    fetchedLat = latitude;
    fetchedLon = longitude;
    cache.clear();
    if (hasOrigin) {
      setState(() {
        loading = true;
        error = null;
      });
      fetch(category);
    } else {
      setState(() {
        loading = false;
        error = null;
      });
    }
  }

  /// Searches around another stop.
  void chooseOrigin(GalaLocation place) {
    if (place.latitude == latitude && place.longitude == longitude) return;
    setState(() {
      chosenLat = place.latitude;
      chosenLon = place.longitude;
      fetchedLat = place.latitude;
      fetchedLon = place.longitude;
      cache.clear();
      loading = true;
      error = null;
    });
    fetch(category);
  }

  Future<void> fetch(PlaceCategory target) async {
    final token = ++request;
    try {
      final places = await widget.api.nearbyPlaces(
        latitude,
        longitude,
        target,
      );
      if (!mounted || token != request) return;
      setState(() {
        cache[target] = places;
        loading = false;
        error = null;
      });
    } catch (e) {
      if (!mounted || token != request) return;
      setState(() {
        loading = false;
        error = 'Could not load nearby places.\n$e';
      });
    }
  }

  void select(PlaceCategory next) {
    if (next == category) return;
    final needsLoad = !cache.containsKey(next);
    setState(() {
      category = next;
      error = null;
      loading = needsLoad;
    });
    if (needsLoad) fetch(next);
  }

  void retry() {
    setState(() {
      loading = true;
      error = null;
    });
    fetch(category);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.places.length > 1) ...[
          Text(
            'Search near',
            style: TextStyle(
              color: context.muted,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0; i < widget.places.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      avatar: i == widget.primaryIndex
                          ? Icon(
                              Icons.star_rounded,
                              size: 18,
                              color: context.brandColor,
                            )
                          : null,
                      label: Text(
                        '${i + 1}. ${shortName(widget.places[i].name)}',
                      ),
                      selected: widget.places[i].latitude == latitude &&
                          widget.places[i].longitude == longitude,
                      showCheckmark: false,
                      onSelected: (_) => chooseOrigin(widget.places[i]),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        if (!hasOrigin)
          const MessageCard(
            'Add a location first and we will suggest places nearby.',
          )
        else ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final option in PlaceCategory.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      avatar: Icon(
                        option.icon,
                        size: 18,
                        color: category == option
                            ? context.brandColor
                            : context.muted,
                      ),
                      label: Text(option.label),
                      selected: category == option,
                      showCheckmark: false,
                      onSelected: (_) => select(option),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            value: localOnly,
            onChanged: (value) => setState(() => localOnly = value),
            title: const Text(
              'Local independents only',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          results(),
        ],
      ],
    );
  }

  Widget results() {
    if (loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (error != null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(Icons.cloud_off_outlined, color: context.muted),
              const SizedBox(width: 12),
              Expanded(child: Text(error!, style: const TextStyle(fontSize: 13))),
              TextButton(onPressed: retry, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }
    final all = cache[category] ?? const <NearbyPlace>[];
    final filtered = all
        .where((place) => !localOnly || !place.isChain)
        .toList();
    if (filtered.isEmpty) {
      return MessageCard(
        all.isEmpty
            ? 'No ${category.label.toLowerCase()} found within 1.5 km. OpenStreetMap coverage varies, so try another category.'
            : 'Only chains found nearby. Turn off "Local independents only" to see them.',
      );
    }
    // A fixed-height window that scrolls on its own, so a long list never
    // pushes the rest of the page away.
    return Card(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: _windowHeight),
        child: ListView.separated(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          physics: const ClampingScrollPhysics(),
          itemCount: filtered.length,
          separatorBuilder: (context, index) => const Divider(),
          itemBuilder: (_, i) => tile(filtered[i]),
        ),
      ),
    );
  }

  Widget tile(NearbyPlace place) {
    final added = widget.isAdded(place);
    final subtitle = [
      distanceLabel(place.distanceKm),
      if (place.detail.isNotEmpty) place.detail,
    ].join(' · ');
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: context.soft,
        child: Icon(category.icon, size: 20, color: context.brandColor),
      ),
      title: Text(
        place.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
      // Tap a place to read about it before deciding to add it.
      onTap: () => openPlacePage(
        context,
        api: widget.api,
        name: place.name,
        latitude: place.latitude,
        longitude: place.longitude,
        website: place.website,
      ),
      trailing: added
          ? Icon(Icons.check_circle, color: context.brandColor)
          : IconButton(
              tooltip: 'Add as a stop',
              icon: Icon(Icons.add_circle_outline, color: context.brandColor),
              onPressed: () => widget.onAdd(place),
            ),
    );
  }
}
