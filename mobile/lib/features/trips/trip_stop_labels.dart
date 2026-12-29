import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'trip_details.dart';

class TripStopMarker {
  TripStopMarker(this.position, this.name);

  final LatLng position;
  final String name;
  final visits = <int>[];

  String get badge => visits.length <= 2
      ? visits.join('·')
      : '${visits.first}+${visits.length - 1}';
  double get width => math.max(24.0, badge.length * 8.0 + 10);

  static List<TripStopMarker> forStops(List<TripStop> stops) {
    final groups = <LatLng, TripStopMarker>{};
    for (final (index, stop) in stops.indexed) {
      final point = stop.position;
      if (point == null) continue;
      final marker = groups.putIfAbsent(
        point,
        () => TripStopMarker(point, stop.name),
      );
      marker.visits.add(index + 1);
    }
    return groups.values.toList();
  }
}

void zoomToTripStop(BuildContext context, LatLng position) {
  final map = MapController.of(context);
  map.move(position, map.camera.zoom.clamp(11, 19));
}

class TripStopLabels extends StatelessWidget {
  const TripStopLabels({
    super.key,
    required this.stops,
    this.hasExpandButton = false,
  });
  final List<TripStopMarker> stops;
  final bool hasExpandButton;

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    final size = camera.nonRotatedSize;
    if (size.width < 40 || size.height < 40) return const SizedBox.shrink();
    final viewport = Offset.zero & size;
    final visible =
        <({Offset point, String name, LatLng position, double width})>[];
    final world = camera.getWorldWidthAtZoom();
    for (final stop in stops) {
      final position = stop.position;
      var point = camera.latLngToScreenOffset(position);
      // Match the visible copy of the marker across the date line.
      if (world > 0) {
        final copies = ((size.width / 2 - point.dx) / world).round();
        point = point.translate(copies * world, 0);
      }
      if (viewport.contains(point)) {
        visible.add((
          point: point,
          name: stop.name,
          position: position,
          width: stop.width,
        ));
      }
    }

    final colors = Theme.of(context).colorScheme;
    final style = TextStyle(
      fontFamily: 'Onest',
      fontSize: 12,
      fontWeight: FontWeight.w700,
      height: 1.15,
      color: colors.primary,
    );
    final occupied = [
      Rect.fromLTWH(size.width - 48, 0, 48, 48),
      if (hasExpandButton) Rect.fromLTWH(0, size.height - 48, 48, 48),
      for (final stop in visible)
        Rect.fromCenter(center: stop.point, width: stop.width, height: 24),
    ];
    final labels = <Widget>[];
    for (final stop in visible) {
      final text = TextPainter(
        text: TextSpan(text: stop.name, style: style),
        maxLines: 1,
        ellipsis: '…',
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout(maxWidth: math.min(144, size.width - 24));
      final w = text.width.ceilToDouble() + 10;
      final h = text.height.ceilToDouble() + 4;
      text.dispose();
      final x = stop.point.dx;
      final y = stop.point.dy;
      if (w + 6 > size.width || h + 25 > size.height) continue;
      final left = (x - w / 2).clamp(3.0, size.width - w - 3);
      final top = (y - h / 2).clamp(3.0, size.height - h - 22);
      for (final rect in [
        Rect.fromLTWH(x + stop.width / 2 + 2, top, w, h),
        Rect.fromLTWH(x - stop.width / 2 - 2 - w, top, w, h),
        Rect.fromLTWH(left, y - h - 14, w, h),
        Rect.fromLTWH(left, y + 14, w, h),
        for (final dx in [x + 7, x - w - 7])
          for (final dy in [y + 8, y - h - 8])
            Rect.fromLTWH(dx.clamp(3.0, size.width - w - 3), dy, w, h),
      ]) {
        if (rect.left < 3 ||
            rect.right > size.width - 3 ||
            rect.top < 3 ||
            rect.bottom > size.height - 22 ||
            occupied.any(rect.overlaps)) {
          continue;
        }
        occupied.add(rect.inflate(2));
        labels.add(
          Positioned.fromRect(
            rect: rect,
            child: GestureDetector(
              onTap: () => zoomToTripStop(context, stop.position),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.surface.withValues(alpha: .94),
                  borderRadius: BorderRadius.circular(3),
                ),
                child: Center(
                  child: Text(
                    stop.name,
                    style: style,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
          ),
        );
        break;
      }
    }
    return ExcludeSemantics(child: Stack(children: labels));
  }
}
