import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../routing/app_routes.dart';

import 'trip_summary.dart';

class TripList extends ConsumerStatefulWidget {
  const TripList({super.key, required this.recent});
  static const recentLimit = 3;
  final bool recent;

  @override
  ConsumerState<TripList> createState() => _TripListState();
}

class _TripListState extends ConsumerState<TripList> {
  int? selectedYear;

  @override
  Widget build(BuildContext context) {
    return ref
        .watch(tripsProvider)
        .when(
          loading: () => const LinearProgressIndicator(
            semanticsLabel: 'Wczytywanie podróży',
          ),
          error: (_, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Nie udało się pobrać podróży.'),
              TextButton(
                onPressed: () => ref.invalidate(tripsProvider),
                child: const Text('Spróbuj ponownie'),
              ),
            ],
          ),
          data: (trips) {
            if (trips.isEmpty) return const Text('Nie masz jeszcze podróży.');
            final years = trips.map((trip) => trip.start.year).toSet();
            final year = years.contains(selectedYear) ? selectedYear : null;
            final visible = widget.recent
                ? trips.take(TripList.recentLimit)
                : trips.where(
                    (trip) => year == null || trip.start.year == year,
                  );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!widget.recent)
                  DropdownButton<int?>(
                    value: year,
                    hint: const Text('Wszystkie lata'),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('Wszystkie lata'),
                      ),
                      for (final y in years)
                        DropdownMenuItem<int?>(value: y, child: Text('$y')),
                    ],
                    onChanged: (value) => setState(() => selectedYear = value),
                  ),
                for (final trip in visible)
                  if (widget.recent)
                    _RecentTripRow(trip: trip)
                  else
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(trip.title),
                      subtitle: Text(trip.dateLabel),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => context.push(
                        '${AppRoutes.dashboard}/trips/${trip.id}',
                      ),
                    ),
              ],
            );
          },
        );
  }
}

class _RecentTripRow extends StatelessWidget {
  const _RecentTripRow({required this.trip});
  final TripSummary trip;

  static const months = [
    'sty',
    'lut',
    'mar',
    'kwi',
    'maj',
    'cze',
    'lip',
    'sie',
    'wrz',
    'paź',
    'lis',
    'gru',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      minVerticalPadding: 10,
      minLeadingWidth: 32,
      leading: ExcludeSemantics(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              trip.start.day.toString().padLeft(2, '0'),
              style: theme.textTheme.titleLarge?.copyWith(
                height: 1.05,
                color: theme.colorScheme.primary,
              ),
            ),
            Text(
              months[trip.start.month - 1],
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ),
      ),
      title: Text(
        trip.title,
        style: theme.textTheme.titleMedium?.copyWith(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          letterSpacing: -.4,
        ),
      ),
      subtitle: Text(trip.dateLabel, style: theme.textTheme.bodyMedium),
      trailing: const Icon(Icons.chevron_right, size: 19),
      onTap: () => context.push('${AppRoutes.dashboard}/trips/${trip.id}'),
    );
  }
}
