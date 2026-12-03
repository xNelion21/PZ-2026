import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_session.dart';
import 'api_client.dart';

final apiBaseUrlProvider = Provider<String>((ref) => configuredApiBaseUrl);

final apiClientProvider = Provider<Dio>((ref) {
  final session = ref.watch(authSessionProvider);
  final client = createApiClient(
    baseUrl: ref.watch(apiBaseUrlProvider),
    readAccessToken: () async => session.token,
    onTokenRejected: session.invalidate,
  );
  ref.onDispose(client.close);
  return client;
});
