import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:pz_mobile/core/network/api_client_provider.dart';
import 'package:pz_mobile/features/trips/trip_details.dart';
import 'package:pz_mobile/features/trips/trip_map_geometry.dart';
import 'package:pz_mobile/features/trips/trip_summary.dart';
import 'package:pz_mobile/features/trips/trips_overview.dart';
import 'package:pz_mobile/features/trips/trips_overview_map.dart';

TripSummary summary(int id) => TripSummary(
  id,
  'Podróż $id',
  DateTime(2025 + id % 2, 12, 30),
  DateTime(2026 + id % 2, 1, 2),
);

MappedTrip route(int id) {
  final start = LatLng(50 + id % 10 * .2, 15 + id ~/ 10 * .25);
  final end = LatLng(52 + id % 10 * .1, 21 + id ~/ 10 * .3);
  const leg = (from: 0, to: 1, transport: 'TRAIN');
  final trip = TripDetails(
    summary(id),
    null,
    [
      (order: 0, name: 'Start $id', country: null, position: start),
      (order: 1, name: 'Meta $id', country: null, position: end),
    ],
    const [leg],
  );
  return (
    trip: trip,
    geometry: TripMapGeometry(
      [
        (leg: leg, points: [start, end]),
      ],
      [start, end],
      false,
    ),
  );
}

void main() {
  test('Nearby visits separate with zoom, also across the date line', () {
    final visits = [
      for (final lng in [179.9, -179.9, 179.9])
        (trip: summary(1), name: 'Port', point: LatLng(12, lng)),
    ];
    expect(clusterVisits(visits, 3).single.visits, hasLength(3));
    expect(clusterVisits(visits, 15).map((g) => g.visits.length), [2, 1]);
  });

  test(
    'Limit parallel loads, cache the same road, retry only failed trips',
    () async {
      final trips = List.generate(12, summary);
      final client = Dio();
      var active = 0, peak = 0, roads = 0, details = 0;
      var fail = true;
      final points = [
        {'name': 'A', 'orderIndex': 0, 'latitude': 50, 'longitude': 10},
        {'name': 'B', 'orderIndex': 1, 'latitude': 51, 'longitude': 12},
      ];
      client.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) async {
            active++;
            if (active > peak) peak = active;
            await Future<void>.delayed(const Duration(milliseconds: 2));
            active--;
            if (request.path == '/api/routes/calculate') {
              roads++;
              handler.resolve(
                Response(
                  requestOptions: request,
                  data: {'coordinates': points},
                ),
              );
              return;
            }
            details++;
            final id = int.parse(request.path.split('/').last);
            if (id == 3 && fail) {
              handler.reject(DioException(requestOptions: request));
              return;
            }
            handler.resolve(
              Response(
                requestOptions: request,
                data: {
                  'id': id,
                  'title': 'Trasa',
                  'startDate': '2025-01-01',
                  'points': points,
                  'segments': [
                    {
                      'fromPointOrderIndex': 0,
                      'toPointOrderIndex': 1,
                      'transportType': 'CAR',
                    },
                  ],
                },
              ),
            );
          },
        ),
      );
      final container = ProviderContainer(
        overrides: [apiClientProvider.overrideWithValue(client)],
      );
      addTearDown(container.dispose);
      final results = StreamController<TripsOverview>();
      addTearDown(results.close);
      container.listen(tripsOverviewProvider(trips), (_, value) {
        if (value is AsyncData<TripsOverview> && !value.isLoading) {
          results.add(value.value);
        }
      });
      final events = StreamIterator(results.stream);
      addTearDown(events.cancel);
      Future<TripsOverview> next() async {
        expect(
          await events.moveNext().timeout(const Duration(seconds: 5)),
          isTrue,
        );
        return events.current;
      }

      expect((await next()).remaining, 8);
      expect((await next()).remaining, 4);
      final partial = await next();
      expect(partial.routes, hasLength(11));
      expect(partial.hasError(2026), isTrue);
      expect(partial.hasError(2025), isFalse);
      fail = false;
      container.invalidate(tripsOverviewProvider(trips));
      final complete = await next();
      expect(complete.routes, hasLength(12));
      expect(complete.hasError(null), isFalse);
      expect(peak, inInclusiveRange(2, 4));
      expect(details, 13);
      expect(roads, 1);
    },
  );

  testWidgets(
    '100 trips: filter lines and markers by start year without reloading',
    (tester) async {
      final routes = List.generate(100, route);
      var loads = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tripsProvider.overrideWith(
              (_) => routes.map((r) => r.trip.summary).toList(),
            ),
            tripsOverviewProvider.overrideWith((_, _) {
              loads++;
              return Stream.value(TripsOverview(routes, const [], 0));
            }),
          ],
          child: const MaterialApp(home: Scaffold(body: TripsOverviewMap())),
        ),
      );
      await tester.pumpAndSettle();
      PolylineLayer layer() =>
          tester.widget(find.byWidgetPredicate((w) => w is PolylineLayer));
      int visits() => tester
          .widget<MarkerLayer>(find.byType(MarkerLayer))
          .markers
          .fold<int>(
            0,
            (n, marker) =>
                n +
                (int.tryParse(
                      (marker.child as IconButton).tooltip!.split(': ').last,
                    ) ??
                    1),
          );
      expect(layer().polylines, hasLength(100));
      expect(layer().simplificationTolerance, greaterThan(0));
      expect(visits(), 200);
      await tester.tap(find.text('Wszystkie lata'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2025').last);
      await tester.pumpAndSettle();
      expect(layer().polylines, hasLength(50));
      expect(visits(), 100);
      final camera = tester
          .widget<FlutterMap>(find.byType(FlutterMap))
          .mapController!;
      final zoom = camera.camera.zoom;
      await tester.tap(find.byTooltip(RegExp('Liczba wizyt')).first);
      await tester.pumpAndSettle();
      expect(camera.camera.zoom, greaterThan(zoom));
      await tester.tap(find.byTooltip('Pokaż wszystkie trasy'));
      await tester.pumpAndSettle();
      expect(camera.camera.zoom, closeTo(zoom, .01));
      await tester.tap(find.text('2025'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Wszystkie lata').last);
      await tester.pumpAndSettle();
      expect(layer().polylines, hasLength(100));
      expect(visits(), 200);
      expect(loads, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('A trip without coordinates leaves the map usable', (
    tester,
  ) async {
    final trip = TripDetails(summary(0), null, const [], const []);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tripsProvider.overrideWith((_) => [trip.summary]),
          tripsOverviewProvider.overrideWith(
            (_, _) => Stream.value(
              TripsOverview(
                [(trip: trip, geometry: const TripMapGeometry([], [], false))],
                const [],
                0,
              ),
            ),
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: TripsOverviewMap())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Brak punktów na mapie'), findsOneWidget);
    expect(find.byType(FlutterMap), findsOneWidget);
    expect(find.byType(MarkerLayer), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Repeated visits at one location open a unique list of trips', (
    tester,
  ) async {
    final other = route(0);
    final routes = [
      route(0),
      route(0),
      (
        trip: TripDetails(summary(1), null, other.trip.stops, other.trip.legs),
        geometry: other.geometry,
      ),
    ];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tripsProvider.overrideWith((_) => [summary(0), summary(1)]),
          tripsOverviewProvider.overrideWith(
            (_, _) => Stream.value(TripsOverview(routes, const [], 0)),
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: TripsOverviewMap())),
      ),
    );
    await tester.pumpAndSettle();
    final layer = tester.widget<PolylineLayer>(
      find.byWidgetPredicate((w) => w is PolylineLayer),
    );
    expect(layer.polylines, hasLength(1));
    await tester.tap(find.byTooltip('Liczba wizyt: 3').first);
    await tester.pumpAndSettle();
    expect(find.text('Podróż 0'), findsOneWidget);
    expect(find.text('Podróż 1'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
