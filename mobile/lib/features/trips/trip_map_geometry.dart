import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'package:dio/dio.dart';
import 'package:flutter_map/flutter_map.dart' show Epsg3857;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../core/network/api_client_provider.dart';
import 'trip_details.dart';

// Keep neighbouring points on the same copy of the world at the date line.
LatLng _near(LatLng point, double longitude) => LatLng(
  point.latitude,
  point.longitude + 360 * ((longitude - point.longitude) / 360).round(),
);

List<LatLng> _flightArc(LatLng start, LatLng end) {
  // Draw one quadratic curve in the same projection as the map.
  const crs = Epsg3857();
  final a = crs.latLngToOffset(start, 0), b = crs.latLngToOffset(end, 0);
  final delta = b - a;
  final mid = (a + b) / 2;
  final world = crs.scale(0);
  final control = Offset(
    mid.dx + .3 * delta.dy,
    (mid.dy - .3 * delta.dx).clamp(0, world),
  );
  final arc = [start];
  const samples = 80;
  for (var i = 1; i < samples; i++) {
    final t = i / samples, u = 1 - t;
    final point = a * (u * u) + control * (2 * u * t) + b * (t * t);
    arc.add(
      LatLng(
        crs.offsetToLatLng(point, 0).latitude,
        start.longitude + (point.dx - a.dx) * 360 / world,
      ),
    );
  }
  return arc..add(end);
}

typedef TripMapLine = ({TripLeg leg, List<LatLng> points});

typedef DisplayLeg = ({TripMapLine line, bool bothWays});

bool _samePlace(LatLng a, LatLng b) =>
    (a.latitude - b.latitude).abs() < 1e-8 &&
    ((a.longitude - b.longitude + 180) % 360 - 180).abs() < 1e-8;

bool _reversePath(TripMapLine a, TripMapLine b) {
  if (a.leg.transport != b.leg.transport ||
      a.points.length != b.points.length ||
      _samePlace(a.points.first, a.points.last)) {
    return false;
  }
  for (var i = 0; i < a.points.length; i++) {
    if (!_samePlace(a.points[i], b.points[b.points.length - 1 - i])) {
      return false;
    }
  }
  return true;
}

List<DisplayLeg> overviewLegs(List<TripMapLine> lines) {
  final display = <DisplayLeg>[];
  for (final line in lines) {
    final index = display.indexWhere((item) => _reversePath(item.line, line));
    if (index < 0) {
      display.add((line: line, bothWays: false));
    } else {
      display[index] = (line: display[index].line, bothWays: true);
    }
  }
  return display;
}

class TripMapGeometry {
  const TripMapGeometry(this.lines, this.fitPoints, this.missingRoad);
  final List<TripMapLine> lines;
  final List<LatLng> fitPoints;
  final bool missingRoad;
}

Future<TripMapGeometry> loadTripGeometry(
  TripDetails trip,
  Future<List<LatLng>> Function(LatLng, LatLng) roadBetween,
) async {
  final stops = <int, LatLng>{};
  double? previous;
  for (final stop in trip.stops) {
    final point = stop.position;
    if (point == null) continue;
    final placed = _near(point, previous ?? point.longitude);
    stops[stop.order] = placed;
    previous = placed.longitude;
  }
  final lines = <TripMapLine>[];
  var missingRoad = false;
  for (final leg in trip.legs) {
    final start = stops[leg.from];
    final destination = stops[leg.to];
    if (start == null || destination == null) continue;
    final end = _near(destination, start.longitude);
    if (leg.transport == 'CAR') {
      try {
        final road = await roadBetween(_near(start, 0), _near(end, 0));
        if (road.length < 2) {
          throw const FormatException('Missing road geometry');
        }
        var longitude = start.longitude;
        final line = <LatLng>[];
        for (final point in road) {
          final placed = _near(point, longitude);
          line.add(placed);
          longitude = placed.longitude;
        }
        lines.add((leg: leg, points: line));
      } on DioException catch (error) {
        if (CancelToken.isCancel(error)) rethrow;
        missingRoad = true;
      } on FormatException {
        missingRoad = true;
      }
    } else {
      lines.add((
        leg: leg,
        points: leg.transport == 'PLANE'
            ? _flightArc(start, end)
            : [start, end],
      ));
    }
  }
  final points = [...stops.values, ...lines.expand((line) => line.points)];
  return TripMapGeometry(lines, fitPointsFor(points), missingRoad);
}

List<LatLng> fitPointsFor(List<LatLng> points) {
  if (points.isEmpty) return [];
  var west = points.first.longitude, east = west;
  var south = points.first.latitude, north = south;
  for (final point in points) {
    west = math.min(west, point.longitude);
    east = math.max(east, point.longitude);
    south = math.min(south, point.latitude);
    north = math.max(north, point.latitude);
  }
  // The map camera expects its centre in the primary world.
  final shift = 360 * (((west + east) / 2) / 360).round();
  return [LatLng(south, west - shift), LatLng(north, east - shift)];
}

final tripGeometryProvider = FutureProvider.autoDispose
    .family<TripMapGeometry, TripDetails>((ref, trip) {
      final client = ref.watch(apiClientProvider);
      final cancel = CancelToken();
      ref.onDispose(cancel.cancel);
      return loadTripGeometry(
        trip,
        (start, end) => fetchRoad(client, start, end, cancel),
      );
    });

Future<List<LatLng>> fetchRoad(
  Dio client,
  LatLng start,
  LatLng end,
  CancelToken cancel,
) async {
  final response = await client.post<Map<String, dynamic>>(
    '/api/routes/calculate',
    data: {
      'points': [
        for (final point in [start, end])
          {'latitude': point.latitude, 'longitude': point.longitude},
      ],
    },
    cancelToken: cancel,
  );
  final coordinates = response.data?['coordinates'];
  if (coordinates is! List) {
    throw const FormatException('Missing coordinates');
  }
  return coordinates.map((value) {
    final point = value is Map<String, dynamic> ? readPosition(value) : null;
    if (point == null) throw const FormatException('Invalid coordinate');
    return point;
  }).toList();
}
