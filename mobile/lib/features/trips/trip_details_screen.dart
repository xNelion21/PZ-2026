import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/api_client_provider.dart';
import '../../routing/app_routes.dart';
import 'trip_details.dart';
import 'transport_style.dart';
import 'trip_map.dart';
import 'trip_map_geometry.dart';
import 'trip_summary.dart';

class TripDetailsScreen extends ConsumerStatefulWidget {
  const TripDetailsScreen({super.key, required this.id});
  final int id;

  @override
  ConsumerState<TripDetailsScreen> createState() => _TripDetailsScreenState();
}

class _TripDetailsScreenState extends ConsumerState<TripDetailsScreen> {
  bool deleting = false;
  TripLeg? selectedLeg;
  final mapKey = GlobalKey();

  void _selectLeg(TripLeg leg) {
    setState(() => selectedLeg = selectedLeg == leg ? null : leg);
    final map = mapKey.currentContext;
    if (map != null) {
      Scrollable.ensureVisible(
        map,
        duration: const Duration(milliseconds: 220),
      );
    }
  }

  Future<void> _delete(String title) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Usunąć podróż?'),
        content: Text('Podróż „$title” zostanie usunięta z dziennika.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Anuluj'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Usuń'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || deleting) return;
    setState(() => deleting = true);
    try {
      await ref.read(apiClientProvider).delete<void>('/api/trips/${widget.id}');
    } catch (_) {
      if (!mounted) return;
      setState(() => deleting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Nie udało się usunąć podróży. Spróbuj ponownie.'),
        ),
      );
      return;
    }
    if (!mounted) return;
    ref.invalidate(tripsProvider);
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: !deleting,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Szczegóły podróży'),
          actions: [
            IconButton(
              tooltip: 'Edytuj podróż',
              icon: const Icon(Icons.edit_outlined),
              onPressed: deleting
                  ? null
                  : () => context.push(AppRoutes.editTrip(widget.id)),
            ),
          ],
          leading: BackButton(
            onPressed: deleting ? () {} : () => context.pop(),
          ),
        ),
        body: SafeArea(
          child: ref
              .watch(tripDetailsProvider(widget.id))
              .when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, _) => Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Nie udało się pobrać podróży.'),
                      TextButton(
                        onPressed: () =>
                            ref.invalidate(tripDetailsProvider(widget.id)),
                        child: const Text('Spróbuj ponownie'),
                      ),
                    ],
                  ),
                ),
                data: (trip) {
                  final names = {
                    for (final stop in trip.stops) stop.order: stop.name,
                  };
                  final outgoing = <int, List<TripLeg>>{};
                  final incoming = {for (final leg in trip.legs) leg.to: leg};
                  for (final leg in trip.legs) {
                    (outgoing[leg.from] ??= []).add(leg);
                  }
                  final hasMap = trip.stops.any(
                    (stop) => stop.position != null,
                  );
                  final availableLegs = hasMap
                      ? ref
                            .watch(tripGeometryProvider(trip))
                            .asData
                            ?.value
                            .lines
                            .map((line) => line.leg)
                            .toSet()
                      : null;
                  return SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          trip.summary.title,
                          style: theme.textTheme.headlineMedium,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          trip.summary.dateLabel,
                          style: theme.textTheme.bodyMedium,
                        ),
                        if (trip.description?.trim().isNotEmpty == true)
                          Padding(
                            padding: const EdgeInsets.only(top: 16),
                            child: Text(
                              trip.description!,
                              style: theme.textTheme.bodyLarge,
                            ),
                          ),
                        const SizedBox(height: 24),
                        if (hasMap) ...[
                          TripMap(
                            key: mapKey,
                            trip: trip,
                            selectedLeg: selectedLeg,
                            onShowAll: () => setState(() => selectedLeg = null),
                          ),
                          const SizedBox(height: 20),
                        ],
                        Text('Trasa', style: theme.textTheme.titleMedium),
                        const SizedBox(height: 12),
                        if (trip.stops.isEmpty)
                          const Text('Brak punktów trasy.'),
                        for (final (index, stop) in trip.stops.indexed) ...[
                          _RouteRow(
                            point: true,
                            first: index == 0,
                            last: index == trip.stops.length - 1,
                            before: incoming[stop.order]?.transport,
                            after: outgoing[stop.order]?.firstOrNull?.transport,
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    stop.name,
                                    style: theme.textTheme.titleMedium,
                                  ),
                                ),
                                if (stop.country != null)
                                  _CountryLabel(code: stop.country!),
                              ],
                            ),
                          ),
                          for (final leg
                              in outgoing[stop.order] ?? const <TripLeg>[])
                            _RouteRow(
                              after: leg.transport,
                              child: Semantics(
                                selected: leg == selectedLeg,
                                child: InkWell(
                                  onTap: availableLegs?.contains(leg) == true
                                      ? () => _selectLeg(leg)
                                      : null,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 5,
                                    ),
                                    child: _Transport(
                                      transport: leg.transport,
                                      selected: selectedLeg == leg,
                                      destination:
                                          index + 1 < trip.stops.length &&
                                              trip.stops[index + 1].order ==
                                                  leg.to
                                          ? null
                                          : names[leg.to] ?? 'Punkt ${leg.to}',
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                        const SizedBox(height: 16),
                        const Divider(),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: deleting
                                ? null
                                : () => _delete(trip.summary.title),
                            icon: const Icon(Icons.delete_outline),
                            label: Text(deleting ? 'Usuwanie…' : 'Usuń podróż'),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
        ),
      ),
    );
  }
}

class _CountryLabel extends StatelessWidget {
  const _CountryLabel({required this.code});
  final String code;

  @override
  Widget build(BuildContext context) {
    final country = code.trim().toUpperCase();
    if (country.isEmpty) return const SizedBox.shrink();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (RegExp(r'^[A-Z]{2}$').hasMatch(country))
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Image.asset(
              'assets/flags/${country.toLowerCase()}.png',
              width: 20,
              height: 15,
              fit: BoxFit.contain,
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
        Text(
          country,
          semanticsLabel: 'Kraj: $country',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ],
    );
  }
}

const _stopDiameter = 10.0;

class _RouteRow extends StatelessWidget {
  const _RouteRow({
    required this.child,
    this.point = false,
    this.first = false,
    this.last = false,
    this.before,
    this.after,
  });
  final Widget child;
  final bool point, first, last;
  final String? before, after;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Stack(
      children: [
        Positioned.fill(
          child: Align(
            alignment: Alignment.centerLeft,
            child: SizedBox(
              width: 16,
              height: double.infinity,
              child: CustomPaint(
                painter: _TimelineStroke(
                  before: first ? null : before,
                  after: last ? null : after,
                  split: point,
                ),
                child: point
                    ? Center(
                        child: Container(
                          width: _stopDiameter,
                          height: _stopDiameter,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: colors.primary, width: 2),
                            color: last ? colors.primary : colors.surface,
                          ),
                        ),
                      )
                    : null,
              ),
            ),
          ),
        ),
        Padding(padding: const EdgeInsets.fromLTRB(30, 7, 0, 7), child: child),
      ],
    );
  }
}

class _TimelineStroke extends CustomPainter {
  const _TimelineStroke({
    required this.before,
    required this.after,
    required this.split,
  });
  final String? before, after;
  final bool split;

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width / 2;
    const stroke = 3.0;
    void draw(String? transport, double start, double end) {
      if (transport == null || end <= start) return;
      final style = TransportStyle.fromCode(transport);
      final paint = Paint()
        ..color = style.color
        ..strokeWidth = stroke;
      final dash = style.pattern.segments;
      final dotSpacing = style.pattern.spacingFactor;
      if (dash != null) {
        for (var y = start; y < end; y += dash[0] + dash[1]) {
          canvas.drawLine(
            Offset(x, y),
            Offset(x, (y + dash[0]).clamp(y, end)),
            paint,
          );
        }
      } else if (dotSpacing != null) {
        for (
          var y = start + stroke / 2;
          y <= end - stroke / 2;
          y += stroke * dotSpacing
        ) {
          canvas.drawCircle(Offset(x, y), stroke / 2, paint);
        }
      } else {
        canvas.drawLine(Offset(x, start), Offset(x, end), paint);
      }
    }

    const clearance = _stopDiameter / 2 + 4;
    if (split) {
      draw(before, 0, size.height / 2 - clearance);
      draw(after, size.height / 2 + clearance, size.height);
    } else {
      draw(after, 0, size.height);
    }
  }

  @override
  bool shouldRepaint(_TimelineStroke old) =>
      before != old.before || after != old.after || split != old.split;
}

class _Transport extends StatelessWidget {
  const _Transport({
    required this.transport,
    required this.destination,
    required this.selected,
  });
  final String transport;
  final String? destination;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final style = TransportStyle.fromCode(transport);
    final label = style.label;
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(style.icon, size: 17, color: style.color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            destination == null ? label : '$label → $destination',
            style: selected
                ? theme.textTheme.bodyMedium?.copyWith(
                    color: style.color,
                    fontWeight: FontWeight.w700,
                  )
                : theme.textTheme.bodyMedium,
          ),
        ),
      ],
    );
  }
}
