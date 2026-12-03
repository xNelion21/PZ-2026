import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/auth/auth_session.dart';
import 'core/network/api_client.dart';
import 'core/network/api_client_provider.dart';
import 'routing/app_router.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  var baseUrl = configuredApiBaseUrl;
  if (baseUrl.isEmpty &&
      kDebugMode &&
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android) {
    final config = jsonDecode(
      await rootBundle.loadString('env/dev.example.json'),
    );
    baseUrl = config['API_BASE_URL'] as String;
  }
  final container = ProviderContainer(
    overrides: [apiBaseUrlProvider.overrideWithValue(baseUrl)],
  );
  final session = container.read(authSessionProvider);
  try {
    await session.restore();
  } on Exception {
    // Login remains available when the previous session cannot be read.
  }
  runApp(
    UncontrolledProviderScope(
      container: container,
      child: TravelJournalApp(router: createAppRouter(session: session)),
    ),
  );
}
