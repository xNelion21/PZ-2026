import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import '../../routing/app_routes.dart';

import 'transport_style.dart';
import 'trip_details.dart';
import 'trip_map_geometry.dart';
import 'trip_stop_labels.dart';

class TripMap extends ConsumerWidget {
  const TripMap({
    super.key,
    required this.trip,
    this.selectedLeg,
    this.onShowAll,
    this.fullscreen = false,
  });
  final TripDetails trip;
  final TripLeg? selectedLeg;
  final VoidCallback? onShowAll;
  final bool fullscreen;

  void _expand(BuildContext context) => context.push(
    '${AppRoutes.dashboard}/trips/${trip.summary.id}/map',
    extra: selectedLeg,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = tripGeometryProvider(trip);
    final colors = Theme.of(context).colorScheme;
    Widget retry(String message) => Row(
      children: [
        Expanded(child: Text(message)),
        TextButton(
          onPressed: () => ref.invalidate(provider),
          child: const Text('Ponów'),
        ),
      ],
    );
    return ref
        .watch(provider)
        .when(
          skipLoadingOnRefresh: false,
          loading: () => const SizedBox(
            height: 240,
            child: Center(
              child: CircularProgressIndicator(
                semanticsLabel: 'Ładowanie trasy',
              ),
            ),
          ),
          error: (_, _) => retry('Nie udało się wczytać mapy.'),
          data: (geometry) {
            if (geometry.fitPoints.isEmpty) return const SizedBox.shrink();
            final selected = geometry.lines
                .where((line) => line.leg == selectedLeg)
                .firstOrNull;
            final overview = overviewLegs(geometry.lines);
            final styles = geometry.lines
                .map((line) => TransportStyle.fromCode(line.leg.transport))
                .toSet();
            final fit = CameraFit.coordinates(
              coordinates: selected == null
                  ? geometry.fitPoints
                  : fitPointsFor(selected.points),
              padding: const EdgeInsets.fromLTRB(32, 32, 32, 38),
              maxZoom: 13,
            );
            final markers = TripStopMarker.forStops(trip.stops);
            final map = ClipRRect(
              borderRadius: BorderRadius.circular(fullscreen ? 0 : 8),
              child: FlutterMap(
                key: ValueKey((geometry, selected?.leg)),
                options: MapOptions(
                  initialCameraFit: fit,
                  onTap: fullscreen ? null : (_, _) => _expand(context),
                  maxZoom: 19,
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                  ),
                ),
                children: [
                  const TripBaseTiles(),
                  PolylineLayer(
                    simplificationTolerance: 0,
                    polylines: [
                      for (final line
                          in selected == null
                              ? overview.map((item) => item.line)
                              : geometry.lines)
                        if (line.leg != selected?.leg)
                          transportLine(line, muted: selected != null),
                      if (selected != null) transportLine(selected),
                    ],
                  ),
                  _TransportMarkers(
                    lines: selected == null
                        ? overview
                        : [(line: selected, bothWays: false)],
                    directional: selected != null,
                  ),
                  TripStopLabels(stops: markers, hasExpandButton: !fullscreen),
                  MarkerLayer(
                    markers: [
                      for (final stop in markers)
                        Marker(
                          point: stop.position,
                          width: stop.width < 44 ? 44 : stop.width,
                          height: 44,
                          child: Builder(
                            builder: (context) => IconButton(
                              padding: EdgeInsets.zero,
                              tooltip:
                                  '${stop.name}${stop.visits.first == 1 && stop.visits.last == trip.stops.length && stop.visits.length > 1 ? ' · start i meta' : ''} · przystanki: ${stop.visits.join(', ')}',
                              onPressed: () =>
                                  zoomToTripStop(context, stop.position),
                              icon: Container(
                                width: stop.width,
                                height: 24,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  color: colors.primary,
                                  border: Border.all(
                                    color: colors.onPrimary,
                                    width: 2,
                                  ),
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    stop.badge,
                                    style: TextStyle(
                                      color: colors.onPrimary,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  Align(
                    alignment: Alignment.topRight,
                    child: Builder(
                      builder: (context) => IconButton.filledTonal(
                        tooltip: 'Pokaż całą trasę',
                        icon: const Icon(Icons.fit_screen_outlined, size: 19),
                        onPressed: selected != null
                            ? onShowAll
                            : () => MapController.of(context).fitCamera(fit),
                      ),
                    ),
                  ),
                  if (!fullscreen)
                    Align(
                      alignment: Alignment.bottomLeft,
                      child: IconButton.filledTonal(
                        tooltip: 'Otwórz mapę na pełnym ekranie',
                        icon: const Icon(Icons.fullscreen, size: 20),
                        onPressed: () => _expand(context),
                      ),
                    ),
                  SimpleAttributionLayer.singleLink(
                    text: '© OpenStreetMap · Eurostat/GISCO',
                    backgroundColor: colors.surface,
                    textStyle: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            );
            return Column(
              children: [
                if (fullscreen)
                  Expanded(child: map)
                else
                  SizedBox(height: 240, child: map),
                if (fullscreen && styles.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Wrap(
                        spacing: 16,
                        runSpacing: 4,
                        children: [
                          for (final style in styles)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(style.icon, size: 15, color: style.color),
                                const SizedBox(width: 4),
                                Text(
                                  style.label,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                if (geometry.missingRoad)
                  retry('Nie udało się pobrać trasy samochodowej.'),
              ],
            );
          },
        );
  }
}

class TripBaseTiles extends StatelessWidget {
  const TripBaseTiles({super.key});

  @override
  Widget build(BuildContext context) => MapCamera.of(context).zoom < 6
      ? const _BaseTiles('OSMPositronBackground')
      : const _BaseTiles('OSMPositronComposite');
}

class _BaseTiles extends StatelessWidget {
  const _BaseTiles(this.layer);
  final String layer;

  @override
  Widget build(BuildContext context) => TileLayer(
    key: ValueKey(layer),
    urlTemplate:
        'https://gisco-services.ec.europa.eu/maps/tiles/'
        '$layer/EPSG3857/{z}/{x}/{y}.png',
    userAgentPackageName: 'pl.pz2026.pz_mobile',
    maxNativeZoom: 18,
  );
}

class TripMapScreen extends ConsumerStatefulWidget {
  const TripMapScreen({super.key, required this.id, this.initialLeg});
  final int id;
  final TripLeg? initialLeg;

  @override
  ConsumerState<TripMapScreen> createState() => _TripMapScreenState();
}

class _TripMapScreenState extends ConsumerState<TripMapScreen> {
  late TripLeg? selected = widget.initialLeg;

  @override
  Widget build(BuildContext context) {
    final provider = tripDetailsProvider(widget.id);
    final trip = ref.watch(provider);
    return Scaffold(
      appBar: AppBar(
        title: Text(trip.asData?.value.summary.title ?? 'Mapa podróży'),
      ),
      body: SafeArea(
        child: trip.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Center(
            child: TextButton(
              onPressed: () => ref.invalidate(provider),
              child: const Text('Spróbuj ponownie'),
            ),
          ),
          data: (data) => data.stops.any((stop) => stop.position != null)
              ? TripMap(
                  fullscreen: true,
                  trip: data,
                  selectedLeg: selected,
                  onShowAll: () => setState(() => selected = null),
                )
              : const Center(child: Text('Brak punktów trasy.')),
        ),
      ),
    );
  }
}

Polyline transportLine(TripMapLine line, {bool muted = false}) {
  final style = TransportStyle.fromCode(line.leg.transport);
  return Polyline(
    points: line.points.map(_mapPoint).toList(growable: false),
    pattern: style.pattern,
    color: muted ? Color.lerp(style.color, Colors.white, .72)! : style.color,
    strokeWidth: 4,
    borderColor: Colors.white,
    borderStrokeWidth: 1,
  );
}

// Camera fitting uses continuous longitudes, but map layers expect ±180°.
LatLng _mapPoint(LatLng point) => point.longitude.abs() <= 180
    ? point
    : LatLng(point.latitude, (point.longitude + 180) % 360 - 180);

class _TransportMarkers extends StatelessWidget {
  _TransportMarkers({
    required List<DisplayLeg> lines,
    required this.directional,
  }) : symbols = [
         for (final item in lines)
           (
             line: item.line,
             bothWays: item.bothWays,
             middle: _middleOfLine(item.line),
           ),
       ];
  final bool directional;
  final List<
    ({TripMapLine line, bool bothWays, ({LatLng point, double angle}) middle})
  >
  symbols;

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    final markers = <Marker>[];
    for (final symbol in symbols) {
      final points = symbol.line.points;
      final center = camera.projectAtZoom(symbol.middle.point);
      // Leave both city markers visible on short legs, even when zoomed out.
      if ((center - camera.projectAtZoom(points.first)).distance < 30 ||
          (center - camera.projectAtZoom(points.last)).distance < 30) {
        continue;
      }
      final style = TransportStyle.fromCode(symbol.line.leg.transport);
      final angle = style == TransportStyle.plane ? symbol.middle.angle : 0.0;
      final extra = directional || symbol.bothWays;
      markers.add(
        Marker(
          point: _mapPoint(symbol.middle.point),
          width: extra ? 40 : 24,
          height: 24,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Transform.rotate(
                    angle: angle,
                    child: Icon(
                      style.icon,
                      size: 18,
                      color: style.color,
                      semanticLabel: style.label,
                    ),
                  ),
                  if (extra)
                    Transform.rotate(
                      angle: directional ? symbol.middle.angle : 0,
                      child: Icon(
                        directional ? Icons.arrow_upward : Icons.sync_alt,
                        size: 15,
                        color: style.color,
                        semanticLabel: directional
                            ? 'Kierunek przejazdu'
                            : 'Tam i z powrotem',
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return MarkerLayer(markers: markers);
  }
}

({LatLng point, double angle}) _middleOfLine(TripMapLine line) {
  final points = line.points;
  if (line.leg.transport == 'PLANE') {
    final i = points.length ~/ 2;
    return (
      point: points[i],
      angle: degToRadian(
        const Distance().bearing(points[i - 1], points[i + 1]),
      ),
    );
  }
  // Measure along the drawn road, whose coordinates may be unevenly spaced.
  const crs = Epsg3857();
  final path = points.map((point) => crs.latLngToOffset(point, 0)).toList();
  final lengths = [
    for (var i = 1; i < path.length; i++) (path[i] - path[i - 1]).distance,
  ];
  var remaining = lengths.fold<double>(0, (a, b) => a + b) / 2;
  for (var i = 0; i < lengths.length; i++) {
    final length = lengths[i];
    if (length > 0 && remaining <= length) {
      final t = remaining / length;
      final pixel = Offset.lerp(path[i], path[i + 1], t)!;
      final longitude =
          points[i].longitude +
          (points[i + 1].longitude - points[i].longitude) * t;
      return (
        point: LatLng(crs.offsetToLatLng(pixel, 0).latitude, longitude),
        angle: (path[i + 1] - path[i]).direction + math.pi / 2,
      );
    }
    remaining -= length;
  }
  return (point: points.first, angle: 0);
}
