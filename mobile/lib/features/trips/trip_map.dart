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
                  Builder(
                    builder: (context) => MapCamera.of(context).zoom < 6
                        ? const _BaseTiles('OSMPositronBackground')
                        : const _BaseTiles('OSMPositronComposite'),
                  ),
                  PolylineLayer(
                    simplificationTolerance: 0,
                    polylines: [
                      for (final line in geometry.lines)
                        if (line.leg != selected?.leg)
                          _transportLine(line, muted: selected != null),
                      if (selected != null) _transportLine(selected),
                    ],
                  ),
                  _TransportMarkers(
                    lines: selected == null ? geometry.lines : [selected],
                  ),
                  TripStopLabels(
                    stops: trip.stops,
                    hasExpandButton: !fullscreen,
                  ),
                  MarkerLayer(
                    markers: [
                      for (final stop in trip.stops)
                        if (stop.position case final point?)
                          Marker(
                            point: point,
                            width: 44,
                            height: 44,
                            child: Builder(
                              builder: (context) => IconButton(
                                tooltip: 'Przybliż: ${stop.name}',
                                onPressed: () => zoomToTripStop(context, point),
                                icon: Container(
                                  width: 13,
                                  height: 13,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: colors.primary,
                                    border: Border.all(
                                      color: colors.onPrimary,
                                      width: 2,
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

Polyline _transportLine(TripMapLine line, {bool muted = false}) {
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
  _TransportMarkers({required List<TripMapLine> lines})
    : symbols = [
        for (final line in lines) (line: line, position: _middleOfLine(line)),
      ];
  final List<({TripMapLine line, LatLng position})> symbols;

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    final markers = <Marker>[];
    for (final symbol in symbols) {
      final points = symbol.line.points;
      final center = camera.projectAtZoom(symbol.position);
      // Leave both city markers visible on short legs, even when zoomed out.
      if ((center - camera.projectAtZoom(points.first)).distance < 30 ||
          (center - camera.projectAtZoom(points.last)).distance < 30) {
        continue;
      }
      final style = TransportStyle.fromCode(symbol.line.leg.transport);
      final middle = points.length ~/ 2;
      final angle = style == TransportStyle.plane
          ? degToRadian(
              const Distance().bearing(points[middle - 1], points[middle + 1]),
            )
          : 0.0;
      markers.add(
        Marker(
          point: _mapPoint(symbol.position),
          width: 24,
          height: 24,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
              child: Transform.rotate(
                angle: angle,
                child: Icon(
                  style.icon,
                  size: 18,
                  color: style.color,
                  semanticLabel: style.label,
                ),
              ),
            ),
          ),
        ),
      );
    }
    return MarkerLayer(markers: markers);
  }
}

LatLng _middleOfLine(TripMapLine line) {
  final points = line.points;
  if (line.leg.transport == 'PLANE') return points[points.length ~/ 2];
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
      return LatLng(crs.offsetToLatLng(pixel, 0).latitude, longitude);
    }
    remaining -= length;
  }
  return points.first;
}
