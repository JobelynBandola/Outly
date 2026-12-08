import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/constants.dart';
import '../core/geo.dart';
import '../models/cloud_models.dart';
import '../services/cloud.dart';
import '../theme/app_theme.dart';

/// Shares this phone's position with the group while it is switched on.
///
/// Sharing is off by default, runs only while the group page is open, and is
/// switched off (and the shared position deleted) when the page is closed.
class LocationSharer extends ChangeNotifier {
  LocationSharer(this.galaId);
  final String galaId;

  bool sharing = false;
  bool starting = false;
  String? error;
  Position? last;

  StreamSubscription<Position>? _sub;
  ({String name, int color})? _who;
  bool _disposed = false;

  Future<void> start() async {
    if (sharing || starting) return;
    starting = true;
    error = null;
    notifyListeners();
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        error = 'Turn on location services on your phone first.';
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        error = 'Location permission was denied.';
        return;
      }
      if (permission == LocationPermission.deniedForever) {
        error = 'Location is blocked for Outly. Allow it in your phone settings.';
        return;
      }
      _who = await Cloud.instance.identity();
      final first = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      await _publish(first);
      sharing = true;
      _sub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 20,
        ),
      ).listen(
        (position) => _publish(position).catchError((Object e) {
          debugPrint('[Outly Cloud] publish location failed: $e');
        }),
        onError: (Object e) {
          error = 'Lost your location signal.';
          if (!_disposed) notifyListeners();
        },
      );
    } catch (e) {
      error = 'Could not start sharing: ${Cloud.friendlyAuthError(e)}';
      await _sub?.cancel();
      _sub = null;
      sharing = false;
    } finally {
      starting = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> _publish(Position p) {
    last = p;
    final who = _who!;
    return Cloud.instance.publishLocation(
      galaId,
      name: who.name,
      color: who.color,
      latitude: p.latitude,
      longitude: p.longitude,
    );
  }

  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
    final wasSharing = sharing;
    sharing = false;
    if (!_disposed) notifyListeners();
    if (wasSharing) await Cloud.instance.stopSharingLocation(galaId);
  }

  @override
  void dispose() {
    _disposed = true;
    _sub?.cancel();
    if (sharing) Cloud.instance.stopSharingLocation(galaId);
    super.dispose();
  }
}

String _ago(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inSeconds < 60) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  return '${d.inDays} d ago';
}

/// Live map of everyone who is sharing, plus the gala's planned stops.
class GroupMapTab extends StatefulWidget {
  const GroupMapTab({super.key, required this.group, required this.sharer});
  final SharedGala group;
  final LocationSharer sharer;
  @override
  State<GroupMapTab> createState() => _GroupMapTabState();
}

class _GroupMapTabState extends State<GroupMapTab> {
  final mapController = MapController();
  bool fittedOnce = false;
  late final Stream<List<SharedLocation>> locationStream =
      Cloud.instance.locations(widget.group.id);

  List<LatLng> get stops => [
    for (final place in widget.group.toGala().places)
      LatLng(place.latitude, place.longitude),
  ];

  void fit(List<LatLng> points) {
    if (points.isEmpty) return;
    if (points.length == 1) {
      mapController.move(points.first, 16);
      return;
    }
    mapController.fitCamera(
      CameraFit.coordinates(
        coordinates: points,
        padding: const EdgeInsets.all(56),
        maxZoom: 16,
      ),
    );
  }

  Future<void> openInMaps(SharedLocation loc) async {
    final uri = Uri.https('www.google.com', '/maps/search/', {
      'api': '1',
      'query': '${loc.latitude},${loc.longitude}',
    });
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Could not open maps.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = Cloud.instance.uid;
    final sharer = widget.sharer;
    final places = stops;
    return StreamBuilder<List<SharedLocation>>(
      stream: locationStream,
      builder: (context, snap) {
        // Ignore positions older than 3 hours; they are no longer useful.
        // Only current members, and nothing older than 3 hours.
        final people = [
          for (final l in snap.data ?? const <SharedLocation>[])
            if (DateTime.now().difference(l.updatedAt).inHours < 3 &&
                widget.group.member(l.uid) != null)
              l,
        ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
        final points = [
          for (final l in people) LatLng(l.latitude, l.longitude),
          ...places,
        ];
        if (!fittedOnce && points.length > 1) {
          fittedOnce = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) fit(points);
          });
        }
        return Column(
          children: [
            ListenableBuilder(
              listenable: sharer,
              builder: (context, _) => Card(
                margin: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            sharer.sharing ? Icons.location_on : Icons.location_off_outlined,
                            color: sharer.sharing ? context.brandColor : context.muted,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Share my location',
                                  style: TextStyle(fontWeight: FontWeight.w800),
                                ),
                                Text(
                                  sharer.sharing
                                      ? 'Visible to this group while Outly is open on this screen.'
                                      : 'Off. Nobody can see where you are.',
                                  style: TextStyle(color: context.muted, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          if (sharer.starting)
                            const Padding(
                              padding: EdgeInsets.all(12),
                              child: SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                            )
                          else
                            Switch(
                              value: sharer.sharing,
                              onChanged: (on) => on ? sharer.start() : sharer.stop(),
                            ),
                        ],
                      ),
                      if (sharer.error != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6, right: 8),
                          child: Text(
                            sharer.error!,
                            style: const TextStyle(color: Color(0xFFE05545), fontSize: 12.5),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              flex: 5,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Stack(
                    children: [
                      FlutterMap(
                        mapController: mapController,
                        options: MapOptions(
                          initialCenter: points.isEmpty ? defaultMapCenter : points.first,
                          initialZoom: points.isEmpty ? 11 : 15,
                        ),
                        children: [
                          TileLayer(
                            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                            userAgentPackageName: 'com.outly',
                          ),
                          MarkerLayer(
                            markers: [
                              for (var i = 0; i < places.length; i++)
                                Marker(
                                  point: places[i],
                                  width: 28,
                                  height: 28,
                                  child: Container(
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: context.brandColor,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: Colors.white, width: 2),
                                    ),
                                    child: Text(
                                      '${i + 1}',
                                      style: TextStyle(
                                        color: context.onBrand,
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                              for (final l in people)
                                Marker(
                                  point: LatLng(l.latitude, l.longitude),
                                  width: 40,
                                  height: 40,
                                  child: Opacity(
                                    opacity: DateTime.now().difference(l.updatedAt).inMinutes > 15
                                        ? 0.55
                                        : 1,
                                    child: Container(
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: Color(l.colorValue),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: Colors.white,
                                          width: l.uid == me ? 4 : 2,
                                        ),
                                        boxShadow: const [
                                          BoxShadow(blurRadius: 4, color: Colors.black38),
                                        ],
                                      ),
                                      child: Text(
                                        l.name.isEmpty ? '?' : l.name[0].toUpperCase(),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const RichAttributionWidget(
                            attributions: [TextSourceAttribution('OpenStreetMap contributors')],
                          ),
                        ],
                      ),
                      Positioned(
                        top: 8,
                        right: 8,
                        child: Column(
                          children: [
                            FloatingActionButton.small(
                              heroTag: 'fit-group-map',
                              tooltip: 'Show everyone',
                              onPressed: () => fit(points),
                              child: const Icon(Icons.zoom_out_map),
                            ),
                            const SizedBox(height: 8),
                            FloatingActionButton.small(
                              heroTag: 'open-group-chat',
                              tooltip: 'Message the group',
                              onPressed: () => DefaultTabController.maybeOf(context)?.animateTo(0),
                              child: const Icon(Icons.forum_rounded),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              flex: 3,
              child: people.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'Nobody is sharing their location yet.\nTurn it on above to be the first.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: context.muted),
                        ),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.only(top: 6, bottom: 12),
                      children: [
                        for (final l in people)
                          ListTile(
                            dense: true,
                            leading: CircleAvatar(
                              radius: 16,
                              backgroundColor: Color(l.colorValue),
                              child: Text(
                                l.name.isEmpty ? '?' : l.name[0].toUpperCase(),
                                style: const TextStyle(color: Colors.white),
                              ),
                            ),
                            title: Text(
                              l.uid == me ? '${l.name} (you)' : l.name,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            subtitle: Text(_subtitle(l, people, me)),
                            trailing: IconButton(
                              tooltip: 'Open in maps',
                              icon: Icon(Icons.directions_outlined, color: context.brandColor),
                              onPressed: () => openInMaps(l),
                            ),
                            onTap: () => mapController.move(LatLng(l.latitude, l.longitude), 16),
                          ),
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }

  String _subtitle(SharedLocation l, List<SharedLocation> all, String? me) {
    final parts = <String>[];
    final meet = widget.group.toGala().places;
    if (meet.isNotEmpty) {
      // Distance to the first stop, so everyone can see who is close.
      final stop = meet.first;
      final km = distanceKm(l.latitude, l.longitude, stop.latitude, stop.longitude);
      final name = stop.name.isEmpty ? 'the meet-up' : stop.name.split(',').first.trim();
      parts.add(km < 0.15 ? 'At $name' : '${distanceLabel(km)} from $name');
    }
    parts.add('Updated ${_ago(l.updatedAt)}');
    if (l.uid != me) {
      SharedLocation? mine;
      for (final x in all) {
        if (x.uid == me) mine = x;
      }
      if (mine != null) {
        parts.add(
          '${distanceLabel(distanceKm(mine.latitude, mine.longitude, l.latitude, l.longitude))} from you',
        );
      }
    }
    return parts.join(' · ');
  }
}
