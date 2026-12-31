import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client_provider.dart';

String formatTripDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}.${date.month.toString().padLeft(2, '0')}.${date.year}';

class TripSummary {
  const TripSummary(this.id, this.title, this.start, this.end);

  final int id;
  final String title;
  final DateTime start;
  final DateTime? end;

  String get dateLabel {
    return end == null || end == start
        ? formatTripDate(start)
        : '${formatTripDate(start)} – ${formatTripDate(end!)}';
  }

  factory TripSummary.fromJson(Map<String, dynamic> json) {
    final end = json['endDate'] as String?;
    return TripSummary(
      json['id'] as int,
      json['title'] as String,
      DateTime.parse(json['startDate'] as String),
      end == null ? null : DateTime.parse(end),
    );
  }
}

final tripsProvider = FutureProvider.autoDispose<List<TripSummary>>((
  ref,
) async {
  final response = await ref
      .watch(apiClientProvider)
      .get<List<dynamic>>('/api/trips');
  final trips = response.data!
      .cast<Map<String, dynamic>>()
      .map(TripSummary.fromJson)
      .toList();
  trips.sort((a, b) {
    final byDate = b.start.compareTo(a.start);
    return byDate == 0 ? b.id.compareTo(a.id) : byDate;
  });
  return trips;
});
