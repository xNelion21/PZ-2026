import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:pz_mobile/features/trips/trip_details.dart';
import 'package:pz_mobile/features/trips/trip_details_screen.dart';
import 'package:pz_mobile/features/trips/trip_map.dart';
import 'package:pz_mobile/features/trips/trip_map_geometry.dart';
import 'package:pz_mobile/features/trips/trip_summary.dart';

void main() {
  testWidgets('Selecting a short leg highlights it and reveals its symbol', (
    tester,
  ) async {
    final trip = TripDetails(
      TripSummary(1, 'Majorka', DateTime(2026), null),
      null,
      const [
        (
          order: 0,
          name: 'Berlin',
          country: null,
          position: LatLng(52.52, 13.405),
        ),
        (order: 1, name: 'Palma', country: null, position: LatLng(39.57, 2.65)),
        (
          order: 2,
          name: 'Sóller',
          country: null,
          position: LatLng(39.77, 2.72),
        ),
      ],
      const [
        (from: 0, to: 1, transport: 'PLANE'),
        (from: 1, to: 2, transport: 'OTHER'),
      ],
    );
    final geometry = await loadTripGeometry(
      trip,
      (_, _) => fail('Unexpected car leg'),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tripDetailsProvider(1).overrideWith((_) => trip),
          tripGeometryProvider(trip).overrideWith((_) => geometry),
        ],
        child: const MaterialApp(home: TripDetailsScreen(id: 1)),
      ),
    );
    await tester.pump();
    await tester.pump();
    final symbol = find.descendant(
      of: find.byType(FlutterMap),
      matching: find.byIcon(Icons.more_horiz),
    );
    expect(symbol, findsNothing);
    final row = find.text('Inny transport').last;
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(
      tester.widget<TripMap>(find.byType(TripMap)).selectedLeg,
      trip.legs.last,
    );
    expect(symbol, findsOneWidget);
    await tester.tap(find.byTooltip('Pokaż całą trasę'));
    await tester.pumpAndSettle();
    expect(tester.widget<TripMap>(find.byType(TripMap)).selectedLeg, isNull);
    expect(symbol, findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Flight symbol stays on the visible arc across the date line', (
    tester,
  ) async {
    // The arc continues past 180 degrees, while the camera is centred near -178.
    final trip = TripDetails(
      TripSummary(1, 'Przez Pacyfik', DateTime(2026), null),
      null,
      const [
        (order: 0, name: 'Start', country: null, position: LatLng(30, 175)),
        (order: 1, name: 'Cel', country: null, position: LatLng(30, -170)),
      ],
      const [(from: 0, to: 1, transport: 'PLANE')],
    );
    final geometry = await loadTripGeometry(
      trip,
      (_, _) => fail('Unexpected car leg'),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [tripGeometryProvider(trip).overrideWith((_) => geometry)],
        child: MaterialApp(
          home: Material(
            child: Center(
              child: SizedBox(width: 320, child: TripMap(trip: trip)),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    final map = find.byType(FlutterMap);
    final plane = find.descendant(of: map, matching: find.byIcon(Icons.flight));
    expect(plane, findsOneWidget);
    final markerCenter = tester.getCenter(plane);
    expect(tester.getRect(map).contains(markerCenter), isTrue);
    final arc = geometry.lines.single.points;
    final middle = arc[arc.length ~/ 2];
    final camera = MapCamera.of(tester.element(plane));
    final wrapped = LatLng(middle.latitude, middle.longitude - 360);
    final expected =
        tester.getTopLeft(map) + camera.latLngToScreenOffset(wrapped);
    expect((markerCenter - expected).distance, lessThan(1));
    final controller = MapController.of(tester.element(plane));
    for (final (zoom, layer) in [
      (5.9, 'OSMPositronBackground'),
      (6.0, 'OSMPositronComposite'),
      (5.9, 'OSMPositronBackground'),
    ]) {
      controller.move(camera.center, zoom);
      await tester.pump();
      expect(
        tester.widget<TileLayer>(find.byType(TileLayer)).urlTemplate,
        contains('/$layer/'),
      );
    }
    await tester.pumpWidget(const SizedBox());
  });
}
