import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../core/network/api_client_provider.dart';
import 'trip_summary.dart';

typedef TripStop = ({
  int order,
  String name,
  String? country,
  LatLng? position,
});
typedef TripLeg = ({int from, int to, String transport});

LatLng? readPosition(Map<String, dynamic> json) {
  final lat = json['latitude'];
  final lng = json['longitude'];
  if (lat is num && lng is num && lat.abs() <= 90 && lng.abs() <= 180) {
    return LatLng(lat.toDouble(), lng.toDouble());
  }
  return null;
}

class TripDetails {
  const TripDetails(this.summary, this.description, this.stops, this.legs);

  final TripSummary summary;
  final String? description;
  final List<TripStop> stops;
  final List<TripLeg> legs;

  factory TripDetails.fromJson(Map<String, dynamic> json) {
    final stops = [
      for (final p in (json['points'] as List).cast<Map<String, dynamic>>())
        (
          order: p['orderIndex'] as int,
          name: p['name'] as String,
          country: p['countryCode'] as String?,
          position: readPosition(p),
        ),
    ]..sort((a, b) => a.order.compareTo(b.order));
    final legs = [
      for (final s in (json['segments'] as List).cast<Map<String, dynamic>>())
        (
          from: s['fromPointOrderIndex'] as int,
          to: s['toPointOrderIndex'] as int,
          transport: s['transportType'] as String,
        ),
    ]..sort((a, b) => a.from.compareTo(b.from));
    return TripDetails(
      TripSummary.fromJson(json),
      json['description'] as String?,
      stops,
      legs,
    );
  }
}

final tripDetailsProvider = FutureProvider.autoDispose.family<TripDetails, int>(
  (ref, id) {
    final cancel = CancelToken();
    ref.onDispose(cancel.cancel);
    return fetchTripDetails(ref.watch(apiClientProvider), id, cancel);
  },
);

Future<TripDetails> fetchTripDetails(
  Dio client,
  int id,
  CancelToken cancel,
) async {
  final response = await client.get<Map<String, dynamic>>(
    '/api/trips/$id',
    cancelToken: cancel,
  );
  return TripDetails.fromJson(response.data!);
}
