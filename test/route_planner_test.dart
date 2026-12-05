import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import '../lib/core/route_planner.dart';
import '../lib/core/schedule.dart';
import '../lib/models/location.dart';

GalaLocation stop(
  String name,
  double lat,
  double lon, {
  String time = '',
  String date = '',
}) => GalaLocation(
  name: name,
  latitude: lat,
  longitude: lon,
  time: time,
  date: date,
);

/// Shortest distance over every possible order, point 0 first.
double bruteForceKm(List<RoutePoint> points) {
  var best = double.infinity;
  void walk(List<int> order, Set<int> left) {
    if (left.isEmpty) {
      best = min(best, routeDistanceKm(points, order));
      return;
    }
    for (final next in left.toList()) {
      walk([...order, next], {...left}..remove(next));
    }
  }

  walk([0], {for (var i = 1; i < points.length; i++) i});
  return best;
}

List<RoutePoint> randomPoints(Random rng, int n) => [
  for (var i = 0; i < n; i++)
    RoutePoint(13.74 + rng.nextDouble() * 0.08, 121.03 + rng.nextDouble() * 0.08),
];

void main() {
  final start = DateTime(2026, 11, 20);

  test('points on a line are visited in order', () {
    final points = [
      const RoutePoint(14.0, 121.0),
      const RoutePoint(14.3, 121.0),
      const RoutePoint(14.1, 121.0),
      const RoutePoint(14.2, 121.0),
    ];
    final plan = planRoute(points);
    expect(plan.order, [0, 2, 3, 1]);
    expect(plan.exact, isTrue);
  });

  test('A* distance equals the brute-force optimum', () {
    final rng = Random(1);
    for (var n = 3; n <= 7; n++) {
      for (var trial = 0; trial < 10; trial++) {
        final points = randomPoints(rng, n);
        final plan = planRoute(points);
        expect(plan.distanceKm, closeTo(bruteForceKm(points), 1e-9));
        expect(plan.order.first, 0);
        expect(plan.order.toSet().length, n);
      }
    }
  });

  test('heuristic gives the same cost with fewer states than uniform cost', () {
    final points = randomPoints(Random(7), 9);
    final astar = planRoute(points);
    final ucs = planRoute(points, useHeuristic: false);
    expect(astar.distanceKm, closeTo(ucs.distanceKm, 1e-9));
    expect(astar.expanded, lessThan(ucs.expanded));
  });

  test('A* is never longer than nearest-neighbor or the given order', () {
    final rng = Random(3);
    for (var trial = 0; trial < 20; trial++) {
      final points = randomPoints(rng, 8);
      final plan = planRoute(points);
      final nn = routeDistanceKm(points, nearestNeighborOrder(points));
      final given = routeDistanceKm(points, List<int>.generate(8, (i) => i));
      expect(plan.distanceKm, lessThanOrEqualTo(nn + 1e-9));
      expect(plan.distanceKm, lessThanOrEqualTo(given + 1e-9));
    }
  });

  test('too many points fall back to nearest-neighbor', () {
    final plan = planRoute(randomPoints(Random(5), maxExactStops + 2));
    expect(plan.exact, isFalse);
    expect(plan.order.length, maxExactStops + 2);
  });

  test('optimizeStops keeps timed stops first and in time order', () {
    final stops = [
      stop('Lunch', 13.78, 121.07, time: '12:00'),
      stop('Far', 13.90, 121.20),
      stop('Breakfast', 13.77, 121.06, time: '08:00'),
      stop('Near', 13.78, 121.071),
      stop('Mid', 13.82, 121.12),
    ];
    final plan = optimizeStops(stops, start);
    expect(plan.stops.map((s) => s.name).take(2), ['Breakfast', 'Lunch']);
    expect(plan.stops.length, stops.length);
    expect(plan.afterKm, lessThanOrEqualTo(plan.beforeKm + 1e-9));
    // The app re-sorts stops on display; the planned order must survive it.
    final shown = sortStops(plan.stops, start).map((s) => s.name).toList();
    expect(shown, plan.stops.map((s) => s.name).toList());
    // Nearest to the last timed stop comes first among the free stops.
    expect(plan.stops[2].name, 'Near');
  });

  test('optimizeStops keeps days separate', () {
    final stops = [
      stop('A1', 13.78, 121.07),
      stop('A2', 13.90, 121.20),
      stop('A3', 13.79, 121.08),
      stop('B1', 13.78, 121.07, date: '2026-11-21'),
      stop('B2', 13.79, 121.08, date: '2026-11-21'),
    ];
    final plan = optimizeStops(stops, start);
    final names = plan.stops.map((s) => s.name).toList();
    expect(names.take(3).toSet(), {'A1', 'A2', 'A3'});
    expect(names.skip(3).toSet(), {'B1', 'B2'});
    expect(names.first, 'A1'); // no timed stops: first stop stays the start
  });

  test('optimizeStops leaves small days alone', () {
    final stops = [stop('Only', 13.78, 121.07), stop('Two', 13.79, 121.08)];
    final plan = optimizeStops(stops, start);
    expect(plan.stops.map((s) => s.name), ['Only', 'Two']);
    expect(plan.improved, isFalse);
  });
}
