import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/api_client_provider.dart';
import 'trip_details.dart';
import 'trip_summary.dart';

class TripDetailsScreen extends ConsumerStatefulWidget {
  const TripDetailsScreen({super.key, required this.id});
  final int id;

  @override
  ConsumerState<TripDetailsScreen> createState() => _TripDetailsScreenState();
}

class _TripDetailsScreenState extends ConsumerState<TripDetailsScreen> {
  bool deleting = false;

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
          title: Text('Szczegóły podróży', style: theme.textTheme.labelLarge),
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
                  for (final leg in trip.legs) {
                    (outgoing[leg.from] ??= []).add(leg);
                  }
                  return ListView(
                    padding: const EdgeInsets.all(24),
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
                      Text('Trasa', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 12),
                      if (trip.stops.isEmpty) const Text('Brak punktów trasy.'),
                      for (final (index, stop) in trip.stops.indexed) ...[
                        _RouteRow(
                          point: true,
                          first: index == 0,
                          last: index == trip.stops.length - 1,
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  stop.name,
                                  style: theme.textTheme.titleMedium,
                                ),
                              ),
                              if (stop.country != null)
                                Text(
                                  stop.country!,
                                  style: theme.textTheme.bodyMedium,
                                ),
                            ],
                          ),
                        ),
                        for (final leg
                            in outgoing[stop.order] ?? const <TripLeg>[])
                          _RouteRow(
                            child: _Transport(
                              transport: leg.transport,
                              destination:
                                  index + 1 < trip.stops.length &&
                                      trip.stops[index + 1].order == leg.to
                                  ? null
                                  : names[leg.to] ?? 'Punkt ${leg.to}',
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
                  );
                },
              ),
        ),
      ),
    );
  }
}

class _RouteRow extends StatelessWidget {
  const _RouteRow({
    required this.child,
    this.point = false,
    this.first = false,
    this.last = false,
  });
  final Widget child;
  final bool point, first, last;

  @override
  Widget build(BuildContext context) {
    final green = Theme.of(context).colorScheme.primary;
    Widget line(bool visible) => Expanded(
      child: Container(
        width: 1,
        color: visible ? green.withValues(alpha: .4) : null,
      ),
    );
    return Stack(
      children: [
        Positioned.fill(
          child: Align(
            alignment: Alignment.centerLeft,
            child: SizedBox(
              width: 16,
              child: Column(
                children: [
                  line(!first),
                  if (point)
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: green, width: 2),
                        color: last ? green : null,
                      ),
                    ),
                  line(!last),
                ],
              ),
            ),
          ),
        ),
        Padding(padding: const EdgeInsets.fromLTRB(30, 7, 0, 7), child: child),
      ],
    );
  }
}

class _Transport extends StatelessWidget {
  const _Transport({required this.transport, required this.destination});
  final String transport;
  final String? destination;

  @override
  Widget build(BuildContext context) {
    final (icon, label) = switch (transport) {
      'CAR' => (Icons.directions_car_outlined, 'Samochód'),
      'PLANE' => (Icons.flight, 'Samolot'),
      'TRAIN' => (Icons.train_outlined, 'Pociąg'),
      _ => (Icons.more_horiz, 'Inny transport'),
    };
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, size: 17, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            destination == null ? label : '$label → $destination',
            style: theme.textTheme.bodyMedium,
          ),
        ),
      ],
    );
  }
}
