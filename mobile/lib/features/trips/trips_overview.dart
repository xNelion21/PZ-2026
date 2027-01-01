import 'package:dio/dio.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../core/network/api_client_provider.dart';
import 'trip_details.dart';
import 'trip_map_geometry.dart';
import 'trip_summary.dart';

typedef MappedTrip = ({TripDetails trip, TripMapGeometry geometry});
typedef MapVisit = ({TripSummary trip, String name, LatLng point});

class TripsOverview {
  const TripsOverview(this.routes, this.failed, this.remaining);
  final List<MappedTrip> routes;
  final List<TripSummary> failed;
  final int remaining;

  bool hasError(int? year) =>
      failed.any((trip) => year == null || trip.start.year == year) ||
      routes.any(
        (route) =>
            route.geometry.missingRoad &&
            (year == null || route.trip.summary.start.year == year),
      );
}

// The cache belongs to one list revision. Editing/deleting a trip or leaving
// the dashboard releases it. Switching years never starts a new request.
final _overviewCache = Provider.autoDispose
    .family<_OverviewCache, List<TripSummary>>((_, _) => _OverviewCache());

class _OverviewCache {
  final routes = <int, MappedTrip>{};
  final roads = <(LatLng, LatLng), Future<List<LatLng>>>{};
}

final tripsOverviewProvider = StreamProvider.autoDispose
    .family<TripsOverview, List<TripSummary>>((ref, trips) async* {
      if (trips.isEmpty) {
        yield const TripsOverview([], [], 0);
        return;
      }
      final cache = ref.watch(_overviewCache(trips));
      final client = ref.watch(apiClientProvider);
      final cancel = CancelToken();
      ref.onDispose(cancel.cancel);

      Future<List<LatLng>> road(LatLng a, LatLng b) => cache.roads.putIfAbsent(
        (a, b),
        () async {
          try {
            final points = await fetchRoad(client, a, b, cancel);
            if (points.length < 2) throw const FormatException('Missing road');
            return points;
          } catch (_) {
            cache.roads.remove((a, b));
            rethrow;
          }
        },
      );

      final failed = <TripSummary>[];
      Future<void> load(TripSummary summary) async {
        try {
          final trip =
              cache.routes[summary.id]?.trip ??
              await fetchTripDetails(client, summary.id, cancel);
          final geometry = await loadTripGeometry(trip, road);
          cache.routes[summary.id] = (trip: trip, geometry: geometry);
        } catch (_) {
          if (!cancel.isCancelled) failed.add(summary);
        }
      }

      final pending = trips
          .where((trip) => cache.routes[trip.id]?.geometry.missingRoad ?? true)
          .toList();
      // Bound both parallel requests and how often the map rebuilds while loading.
      const batchSize = 4;
      for (var start = 0; start < pending.length; start += batchSize) {
        if (cancel.isCancelled) return;
        final batch = pending.skip(start).take(batchSize);
        await Future.wait(batch.map(load));
        if (cancel.isCancelled) return;
        yield TripsOverview(
          [for (final trip in trips) ?cache.routes[trip.id]],
          List.unmodifiable(failed),
          pending.length - start - batch.length,
        );
      }
      if (pending.isEmpty) {
        yield TripsOverview(cache.routes.values.toList(), const [], 0);
      }
    });

class StopCluster {
  StopCluster(MapVisit first) : visits = [first];
  final List<MapVisit> visits;
  LatLng get anchor => visits.first.point;
}

// Search the 9 neighbouring buckets as well, so stops either side of a grid
// boundary still group together. Distances are screen pixels at integer zoom.
List<StopCluster> clusterVisits(List<MapVisit> visits, int zoom) {
  const crs = Epsg3857();
  const radius = 44.0;
  final world = crs.scale(zoom.toDouble());
  final columns = (world / radius).floor();
  final width = world / columns;
  final buckets = <(int, int), List<StopCluster>>{};
  final clusters = <StopCluster>[];
  for (final visit in visits) {
    final pixel = crs.latLngToOffset(visit.point, zoom.toDouble());
    final x = (pixel.dx / width).floor() % columns;
    final y = (pixel.dy / width).floor();
    StopCluster? closest;
    var best = radius * radius;
    for (var i = x - 1; i <= x + 1; i++) {
      for (var j = y - 1; j <= y + 1; j++) {
        final candidates = buckets[(i % columns, j)];
        if (candidates == null) continue;
        for (final group in candidates) {
          final other = crs.latLngToOffset(group.anchor, zoom.toDouble());
          final dx = (pixel.dx - other.dx + world / 2) % world - world / 2;
          final dy = pixel.dy - other.dy;
          final distance = dx * dx + dy * dy;
          if (distance < best) {
            closest = group;
            best = distance;
          }
        }
      }
    }
    if (closest != null) {
      closest.visits.add(visit);
    } else {
      final group = StopCluster(visit);
      (buckets[(x, y)] ??= []).add(group);
      clusters.add(group);
    }
  }
  return clusters;
}
