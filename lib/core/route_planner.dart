import '../models/location.dart';
import 'format.dart';
import 'geo.dart';
import 'schedule.dart';

/// A* route optimization (AI subject).
///
/// Finds the visiting order with the shortest total travel distance.
/// Point 0 is the fixed start, and the path is open (no return to the start).
///
///   state : which stops are visited + the current stop
///   cost  : distance travelled so far (km, haversine from geo.dart)
///   goal  : every stop visited
///   h     : weight of the minimum spanning tree over {current} + unvisited.
///           Any path through those points is a spanning tree, so this never
///           overestimates (admissible) and is consistent, so the first goal
///           A* pops is the optimal route.

/// Exact search is n * 2^n states. Past this many points we fall back to the
/// nearest-neighbor order instead.
const maxExactStops = 10;

class RoutePoint {
  const RoutePoint(this.latitude, this.longitude);
  final double latitude;
  final double longitude;
}

class RouteResult {
  const RouteResult({
    required this.order,
    required this.distanceKm,
    required this.expanded,
    required this.exact,
  });

  /// Indexes into the input points, starting with 0.
  final List<int> order;
  final double distanceKm;

  /// States A* took off the queue. Used to compare against uniform cost search.
  final int expanded;

  /// False when the input was too big and nearest-neighbor was used.
  final bool exact;
}

List<List<double>> _distances(List<RoutePoint> points) => [
  for (final a in points)
    [
      for (final b in points)
        distanceKm(a.latitude, a.longitude, b.latitude, b.longitude),
    ],
];

double _pathKm(List<List<double>> d, List<int> order) {
  var total = 0.0;
  for (var i = 1; i < order.length; i++) {
    total += d[order[i - 1]][order[i]];
  }
  return total;
}

/// Total distance of visiting [points] in the given [order].
double routeDistanceKm(List<RoutePoint> points, List<int> order) =>
    _pathKm(_distances(points), order);

/// Greedy baseline: always go to the closest unvisited point.
List<int> nearestNeighborOrder(List<RoutePoint> points) {
  if (points.isEmpty) return const [];
  final d = _distances(points);
  final order = [0];
  final left = {for (var i = 1; i < points.length; i++) i};
  while (left.isNotEmpty) {
    final last = order.last;
    var best = left.first;
    for (final j in left) {
      if (d[last][j] < d[last][best]) best = j;
    }
    order.add(best);
    left.remove(best);
  }
  return order;
}

/// Prim's minimum spanning tree weight over the given node indexes.
double _mstKm(List<int> nodes, List<List<double>> d) {
  final k = nodes.length;
  if (k < 2) return 0;
  final key = List<double>.filled(k, double.infinity);
  final used = List<bool>.filled(k, false);
  key[0] = 0;
  var total = 0.0;
  for (var step = 0; step < k; step++) {
    var u = -1;
    for (var i = 0; i < k; i++) {
      if (!used[i] && (u == -1 || key[i] < key[u])) u = i;
    }
    used[u] = true;
    total += key[u];
    for (var v = 0; v < k; v++) {
      if (!used[v]) {
        final w = d[nodes[u]][nodes[v]];
        if (w < key[v]) key[v] = w;
      }
    }
  }
  return total;
}

class _Node {
  _Node(this.f, this.g, this.mask, this.last);
  final double f;
  final double g;
  final int mask;
  final int last;
}

/// Minimal binary min-heap ordered by [_Node.f].
class _Heap {
  final _items = <_Node>[];
  bool get isNotEmpty => _items.isNotEmpty;

  void add(_Node node) {
    _items.add(node);
    var i = _items.length - 1;
    while (i > 0) {
      final parent = (i - 1) ~/ 2;
      if (_items[parent].f <= _items[i].f) break;
      final tmp = _items[parent];
      _items[parent] = _items[i];
      _items[i] = tmp;
      i = parent;
    }
  }

  _Node removeFirst() {
    final top = _items.first;
    final lastItem = _items.removeLast();
    if (_items.isNotEmpty) {
      _items[0] = lastItem;
      var i = 0;
      while (true) {
        final l = 2 * i + 1;
        final r = l + 1;
        var m = i;
        if (l < _items.length && _items[l].f < _items[m].f) m = l;
        if (r < _items.length && _items[r].f < _items[m].f) m = r;
        if (m == i) break;
        final tmp = _items[m];
        _items[m] = _items[i];
        _items[i] = tmp;
        i = m;
      }
    }
    return top;
  }
}

/// Shortest order through [points], keeping point 0 first.
///
/// Set [useHeuristic] to false to run uniform cost search (h = 0) instead,
/// which is the comparison baseline for the research presentation.
RouteResult planRoute(List<RoutePoint> points, {bool useHeuristic = true}) {
  final n = points.length;
  if (n <= 1) {
    return RouteResult(
      order: List<int>.generate(n, (i) => i),
      distanceKm: 0,
      expanded: 0,
      exact: true,
    );
  }
  final d = _distances(points);
  if (n > maxExactStops) {
    final order = nearestNeighborOrder(points);
    return RouteResult(
      order: order,
      distanceKm: _pathKm(d, order),
      expanded: 0,
      exact: false,
    );
  }

  final full = (1 << n) - 1;
  int keyOf(int mask, int last) => mask * n + last;

  double h(int mask, int last) {
    if (!useHeuristic) return 0;
    final nodes = [last];
    for (var i = 0; i < n; i++) {
      if (mask >> i & 1 == 0) nodes.add(i);
    }
    return _mstKm(nodes, d);
  }

  final best = <int, double>{keyOf(1, 0): 0};
  final parent = <int, int>{};
  final heap = _Heap()..add(_Node(h(1, 0), 0, 1, 0));
  var expanded = 0;

  while (heap.isNotEmpty) {
    final node = heap.removeFirst();
    final key = keyOf(node.mask, node.last);
    if (node.g > (best[key] ?? double.infinity) + 1e-12) continue; // stale
    expanded++;
    if (node.mask == full) {
      final order = <int>[];
      int? cur = key;
      while (cur != null) {
        order.add(cur % n);
        cur = parent[cur];
      }
      return RouteResult(
        order: order.reversed.toList(),
        distanceKm: node.g,
        expanded: expanded,
        exact: true,
      );
    }
    for (var next = 0; next < n; next++) {
      if (node.mask >> next & 1 == 1) continue;
      final g = node.g + d[node.last][next];
      final mask = node.mask | (1 << next);
      final nextKey = keyOf(mask, next);
      if (g < (best[nextKey] ?? double.infinity)) {
        best[nextKey] = g;
        parent[nextKey] = key;
        heap.add(_Node(g + h(mask, next), g, mask, next));
      }
    }
  }
  throw StateError('No route found');
}

/// Result of optimizing an outing's stops.
class RoutePlan {
  const RoutePlan({
    required this.stops,
    required this.beforeKm,
    required this.afterKm,
  });

  /// The same stops in the new order. Save these as the gala's `locations`.
  final List<GalaLocation> stops;
  final double beforeKm;
  final double afterKm;

  double get savedKm => beforeKm - afterKm;

  /// True when the new order is meaningfully shorter (more than 50 m).
  bool get improved => savedKm > 0.05;
}

double _stopsKm(List<GalaLocation> stops) {
  var total = 0.0;
  for (var i = 1; i < stops.length; i++) {
    total += distanceKm(
      stops[i - 1].latitude,
      stops[i - 1].longitude,
      stops[i].latitude,
      stops[i].longitude,
    );
  }
  return total;
}

/// Reorders the stops of each day to cut travel distance.
///
/// Stops with a time keep their time order, because the app always shows
/// timed stops first. Only stops without a time can move. Within a day they
/// are reordered starting from the last timed stop (or from the first stop
/// when the day has no timed stops, so it stays the starting point).
RoutePlan optimizeStops(List<GalaLocation> stops, DateTime start) {
  final sorted = sortStops(stops, start);
  final days = <int, List<GalaLocation>>{};
  for (final stop in sorted) {
    days.putIfAbsent(stopDay(stop, start), () => []).add(stop);
  }

  final result = <GalaLocation>[];
  var before = 0.0;
  var after = 0.0;
  for (final day in days.keys.toList()..sort()) {
    final group = days[day]!;
    final timed = group.where((s) => parseTime(s.time) != null).toList();
    final untimed = group.where((s) => parseTime(s.time) == null).toList();

    final anchor = timed.isNotEmpty ? timed.last : untimed.first;
    final free = timed.isNotEmpty ? untimed : untimed.skip(1).toList();

    var ordered = group;
    if (free.length >= 2 && free.length < maxExactStops) {
      final points = [
        RoutePoint(anchor.latitude, anchor.longitude),
        for (final s in free) RoutePoint(s.latitude, s.longitude),
      ];
      final plan = planRoute(points);
      final newFree = [for (final i in plan.order.skip(1)) free[i - 1]];
      ordered = [
        ...timed,
        if (timed.isEmpty) anchor,
        ...newFree,
      ];
    }
    before += _stopsKm(group);
    after += _stopsKm(ordered);
    result.addAll(ordered);
  }
  return RoutePlan(stops: result, beforeKm: before, afterKm: after);
}
