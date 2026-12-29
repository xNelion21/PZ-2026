import 'dart:ui';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:pz_mobile/features/trips/trip_details.dart';
import 'package:pz_mobile/features/trips/trip_map_geometry.dart';

TripDetails tripWith(List<LatLng> stops, List<String> modes) =>
    TripDetails.fromJson({
      'id': 42,
      'title': 'Podróż testowa',
      'startDate': '2026-12-10',
      'points': [
        for (final (i, point) in stops.indexed)
          {
            'orderIndex': i,
            'name': 'Punkt $i',
            'latitude': point.latitude,
            'longitude': point.longitude,
          },
      ],
      'segments': [
        for (final (i, mode) in modes.indexed)
          {
            'fromPointOrderIndex': i,
            'toPointOrderIndex': i + 1,
            'transportType': mode,
          },
      ],
    });

void main() {
  test('Overview keeps opposite flight arcs and distinct roads', () async {
    const a = LatLng(51, 13), b = LatLng(51, 16);
    final trip = tripWith([a, b, a, b, a], ['CAR', 'CAR', 'PLANE', 'PLANE']);
    final geometry = await loadTripGeometry(trip, (start, end) async => [
      start,
      if (start == a) const LatLng(51.5, 15),
      end,
    ]);
    final overview = overviewLegs(geometry.lines);
    expect(geometry.lines, hasLength(4));
    expect(overview.map((item) => item.bothWays), [false, false, false, false]);
    final outbound = overview[2].line.points;
    final inbound = overview[3].line.points;
    expect(outbound[outbound.length ~/ 2].latitude, greaterThan(a.latitude));
    expect(inbound[inbound.length ~/ 2].latitude, lessThan(a.latitude));
  });

  test(
    'Flight curves across the date line and fits in a local viewport',
    () async {
      for (final sign in [1.0, -1.0]) {
        final trip = tripWith(
          [LatLng(30, sign * 175), LatLng(30, -sign * 170)],
          ['PLANE'],
        );
        final geometry = await loadTripGeometry(
          trip,
          (_, _) => fail('Unexpected road request'),
        );
        final arc = geometry.lines.single.points;
        expect(arc.first, LatLng(30, sign * 175));
        expect(arc.last, LatLng(30, sign * 190));
        expect(arc[arc.length ~/ 2].latitude, isNot(30));
        final bounds = geometry.fitPoints;
        expect(
          bounds.last.longitude - bounds.first.longitude,
          closeTo(15, .001),
        );
        final camera = CameraFit.coordinates(coordinates: bounds).fit(
          MapCamera.initialCamera(
            const MapOptions(),
          ).withNonRotatedSize(const Size(320, 240)),
        );
        expect(camera.center.longitude, closeTo(-sign * 177.5, .001));
        for (final point in arc) {
          expect(
            point.latitude,
            inInclusiveRange(bounds.first.latitude, bounds.last.latitude),
          );
        }
      }
    },
  );

  test(
    'Nome to Anadyr crosses the Pacific and frames both stops near Alaska',
    () async {
      const nome = LatLng(64.50, -165.41);
      const anadyr = LatLng(64.73, 177.52);
      final geometry = await loadTripGeometry(
        tripWith([nome, anadyr], ['PLANE']),
        (_, _) => fail('Unexpected road request'),
      );
      final arc = geometry.lines.single.points;
      expect(arc.first, nome);
      expect(arc.last.longitude, closeTo(anadyr.longitude - 360, .001));
      for (var i = 1; i < arc.length; i++) {
        expect((arc[i].longitude - arc[i - 1].longitude).abs(), lessThan(1));
      }
      final bounds = geometry.fitPoints;
      expect(
        bounds.last.longitude - bounds.first.longitude,
        closeTo(17.07, .01),
      );
      final camera = CameraFit.coordinates(coordinates: bounds).fit(
        MapCamera.initialCamera(
          const MapOptions(),
        ).withNonRotatedSize(const Size(320, 240)),
      );
      expect(camera.center.longitude, closeTo(-173.945, .01));
    },
  );

  test(
    'Car uses road coordinates and their extent, train and other use endpoints',
    () async {
      const stops = [
        LatLng(52, 16),
        LatLng(52, 17),
        LatLng(53, 18),
        LatLng(54, 18),
      ];
      final trip = tripWith(stops, ['CAR', 'TRAIN', 'OTHER']);
      const detour = LatLng(51.5, 16.5);
      final geometry = await loadTripGeometry(trip, (a, b) async {
        expect([a, b], stops.take(2).toList());
        return [a, detour, b];
      });
      expect(geometry.lines.map((line) => line.points), [
        [stops[0], detour, stops[1]],
        [stops[1], stops[2]],
        [stops[2], stops[3]],
      ]);
      expect(geometry.fitPoints.first.latitude, detour.latitude);
      expect(geometry.missingRoad, isFalse);

      final partial = await loadTripGeometry(trip, (_, _) async => []);
      expect(partial.missingRoad, isTrue);
      expect(partial.lines.map((line) => line.leg.transport), [
        'TRAIN',
        'OTHER',
      ]);
      expect(
        partial.lines.map((line) => line.points),
        geometry.lines.skip(1).map((line) => line.points),
      );
    },
  );
}
