import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';

import '../../routing/app_routes.dart';
import 'trip_map.dart';
import 'trip_map_geometry.dart';
import 'trip_summary.dart';
import 'trips_overview.dart';

class _Year extends Notifier<int?> {
  @override
  int? build() => null;
  void select(int? year) => state = year;
}

final _year = NotifierProvider.autoDispose<_Year, int?>(_Year.new);

class TripsOverviewMap extends ConsumerWidget {
  const TripsOverviewMap({super.key, this.fullscreen = false});
  final bool fullscreen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trips = ref.watch(tripsProvider);
    final summaries = trips.asData?.value;
    final years = summaries?.map((t) => t.start.year).toSet().toList() ?? [];
    years.sort((a, b) => b.compareTo(a));
    final selected = ref.watch(_year);
    final year = years.contains(selected) ? selected : null;
    final overview = summaries == null || summaries.isEmpty
        ? null
        : tripsOverviewProvider(summaries);
    final result = overview == null ? null : ref.watch(overview);
    final data = result?.value;
    final loading =
        trips.isLoading ||
        result?.isLoading == true ||
        (data?.remaining ?? 0) > 0;
    final error =
        trips.hasError ||
        result?.hasError == true ||
        data?.hasError(year) == true;
    final colors = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(fullscreen ? 0 : 8),
      child: Stack(
        fit: StackFit.expand,
        children: [
          _MapView(
            key: ValueKey(year),
            year: year,
            data: data,
            fullscreen: fullscreen,
          ),
          if (years.isNotEmpty)
            Positioned(
              left: 10,
              top: 8,
              child: Material(
                color: colors.surface,
                elevation: 2,
                borderRadius: BorderRadius.circular(20),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<int?>(
                      borderRadius: BorderRadius.circular(14),
                      isDense: true,
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      value: year,
                      style: Theme.of(context).textTheme.labelMedium,
                      icon: Icon(
                        Icons.keyboard_arrow_down,
                        size: 19,
                        color: colors.primary,
                      ),
                      items: [
                        const DropdownMenuItem<int?>(
                          value: null,
                          child: Text('Wszystkie lata'),
                        ),
                        for (final y in years)
                          DropdownMenuItem<int?>(value: y, child: Text('$y')),
                      ],
                      onChanged: ref.read(_year.notifier).select,
                    ),
                  ),
                ),
              ),
            ),
          if (loading)
            const Align(
              alignment: Alignment.topCenter,
              child: LinearProgressIndicator(
                minHeight: 3,
                semanticsLabel: 'Wczytywanie tras',
              ),
            )
          else if (error)
            Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 19),
                child: FilledButton.tonalIcon(
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('Ponów wczytywanie tras'),
                  onPressed: () {
                    if (overview == null) {
                      ref.invalidate(tripsProvider);
                    } else {
                      ref.invalidate(overview);
                    }
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MapView extends StatefulWidget {
  const _MapView({
    super.key,
    required this.year,
    required this.data,
    required this.fullscreen,
  });
  final int? year;
  final TripsOverview? data;
  final bool fullscreen;

  @override
  State<_MapView> createState() => _MapViewState();
}

class _MapViewState extends State<_MapView> {
  final controller = MapController();
  bool moved = false;
  final lines = <MappedTrip, List<Polyline>>{};
  late List<MapVisit> visits;
  late List<Polyline> visibleLines;
  late CameraFit fit;

  @override
  void initState() {
    super.initState();
    _layers();
  }

  @override
  void didUpdateWidget(_MapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.data == oldWidget.data) return;
    _layers();
    // Incoming batches must not pull the map away from the user's selection.
    if (!moved && (oldWidget.data == null || widget.data?.remaining == 0)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !moved) controller.fitCamera(fit);
      });
    }
  }

  void _layers() {
    final routes =
        widget.data?.routes
            .where(
              (r) =>
                  widget.year == null ||
                  r.trip.summary.start.year == widget.year,
            )
            .toSet() ??
        <MappedTrip>{};
    visits = [
      for (final r in routes)
        for (final stop in r.trip.stops)
          if (stop.position case final point?)
            (trip: r.trip.summary, name: stop.name, point: point),
    ];
    // Identical paths with the same style need only one paint operation.
    // Stops still count every visit, including return journeys.
    lines.removeWhere((route, _) => !routes.contains(route));
    visibleLines = <Polyline>{
      for (final route in routes)
        ...lines.putIfAbsent(
          route,
          () => [
            for (final leg in overviewLegs(route.geometry.lines))
              transportLine(leg.line),
          ],
        ),
    }.toList(growable: false);
    fit = CameraFit.coordinates(
      coordinates: visits.isEmpty
          ? const [LatLng(39, -7), LatLng(59, 28)]
          : fitPointsFor([
              for (final route in routes) ...route.geometry.fitPoints,
            ]),
      padding: const EdgeInsets.fromLTRB(36, 44, 36, 36),
      maxZoom: 12,
    );
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final data = widget.data;
    final empty =
        visits.isEmpty &&
        (data?.remaining ?? 0) == 0 &&
        data?.hasError(widget.year) != true;
    return FlutterMap(
      mapController: controller,
      options: MapOptions(
        initialCameraFit: fit,
        maxZoom: 19,
        minZoom: 0,
        onPositionChanged: (_, gesture) {
          if (gesture) moved = true;
        },
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
        ),
      ),
      children: [
        const TripBaseTiles(),
        if (visibleLines.isNotEmpty)
          PolylineLayer(polylines: visibleLines, simplificationTolerance: 1.0),
        if (visits.isNotEmpty)
          _StopMarkers(visits: visits, onZoom: () => moved = true),
        if (empty && data != null)
          Center(
            child: IgnorePointer(
              child: Material(
                color: colors.surface.withValues(alpha: .94),
                borderRadius: BorderRadius.circular(14),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: Text(
                    'Brak punktów na mapie',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              ),
            ),
          ),
        Positioned(
          top: 4,
          right: 6,
          child: IconButton.filledTonal(
            tooltip: 'Pokaż wszystkie trasy',
            icon: const Icon(Icons.fit_screen_outlined, size: 20),
            onPressed: () {
              moved = false;
              controller.fitCamera(fit);
            },
          ),
        ),
        if (!widget.fullscreen)
          Positioned(
            bottom: 4,
            left: 6,
            child: IconButton.filledTonal(
              tooltip: 'Otwórz mapę na pełnym ekranie',
              icon: const Icon(Icons.fullscreen, size: 21),
              onPressed: () => context.push('${AppRoutes.dashboard}/map'),
            ),
          ),
        SimpleAttributionLayer.singleLink(
          text: '© OpenStreetMap · Eurostat/GISCO',
          backgroundColor: colors.surface,
          textStyle: TextStyle(color: colors.onSurfaceVariant, fontSize: 11),
        ),
      ],
    );
  }
}

class _StopMarkers extends StatefulWidget {
  const _StopMarkers({required this.visits, required this.onZoom});
  final List<MapVisit> visits;
  final VoidCallback onZoom;
  @override
  State<_StopMarkers> createState() => _StopMarkersState();
}

class _StopMarkersState extends State<_StopMarkers> {
  int? level;
  late List<Marker> markers;

  @override
  void didUpdateWidget(_StopMarkers oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visits != oldWidget.visits) level = null;
  }

  void _select(StopCluster group) async {
    final map = MapController.of(context);
    final visits = group.visits;
    final distinct = visits.any((v) => v.point != group.anchor);
    if (distinct && map.camera.zoom < 19) {
      widget.onZoom();
      map.move(group.anchor, (map.camera.zoom + 2).clamp(0, 19));
      return;
    }
    final trips = {for (final v in visits) v.trip.id: v.trip}.values.toList();
    final selected = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
        child: ListView.builder(
          shrinkWrap: true,
          itemCount: trips.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                child: Text(
                  visits.map((v) => v.name).toSet().join(' · '),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              );
            }
            final trip = trips[index - 1];
            return ListTile(
              title: Text(trip.title),
              subtitle: Text(trip.dateLabel),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.pop(context, trip.id),
            );
          },
        ),
      ),
    );
    if (mounted && selected != null) {
      context.push('${AppRoutes.dashboard}/trips/$selected');
    }
  }

  @override
  Widget build(BuildContext context) {
    final zoom = MapCamera.of(context).zoom.floor();
    final colors = Theme.of(context).colorScheme;
    if (level != zoom) {
      level = zoom;
      markers = [
        for (final group in clusterVisits(widget.visits, zoom))
          Marker(
            point: group.anchor,
            width: 44,
            height: 44,
            child: IconButton(
              padding: EdgeInsets.zero,
              tooltip: group.visits.length == 1
                  ? group.visits.first.name
                  : 'Liczba wizyt: ${group.visits.length}',
              onPressed: () => _select(group),
              icon: Container(
                height: group.visits.length == 1 ? 24 : 34,
                width: group.visits.length == 1 ? 24 : 34,
                decoration: BoxDecoration(
                  color: colors.primary,
                  shape: BoxShape.circle,
                  border: Border.all(color: colors.onPrimary, width: 2),
                  boxShadow: const [
                    BoxShadow(
                      color: Colors.black26,
                      blurRadius: 4,
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: group.visits.length == 1
                    ? Icon(Icons.location_on, size: 15, color: colors.onPrimary)
                    : FittedBox(
                        child: Text(
                          '${group.visits.length}',
                          style: TextStyle(
                            color: colors.onPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
              ),
            ),
          ),
      ];
    }
    return MarkerLayer(markers: markers);
  }
}
