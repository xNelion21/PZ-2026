import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:pz_mobile/core/auth/auth_session.dart';
import 'package:pz_mobile/core/network/api_client_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pz_mobile/app.dart';
import 'package:pz_mobile/features/auth/screens/login_screen.dart';
import 'package:pz_mobile/features/auth/screens/register_screen.dart';
import 'package:pz_mobile/features/dashboard/screens/dashboard_screen.dart';
import 'package:pz_mobile/features/trips/trip_summary.dart';
import 'package:pz_mobile/features/trips/trips_overview.dart';
import 'package:pz_mobile/core/theme/app_theme.dart';
import 'package:pz_mobile/routing/app_router.dart';
import 'package:pz_mobile/routing/app_routes.dart';

void main() {
  testWidgets('Dashboard fits three complete recent rows above navigation', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
    addTearDown(tester.view.reset);
    for (final size in [const Size(393, 873), const Size(360, 640)]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tripsOverviewProvider.overrideWith(
              (_, _) => Stream.value(const TripsOverview([], [], 0)),
            ),
            tripsProvider.overrideWith(
              (_) => [
                for (final title in [
                  'Podróż w planach',
                  'Spacer po Wrocławiu',
                  'Z Legnicy na Majorkę',
                  'Berlin',
                ])
                  TripSummary(1, title, DateTime(2026, 12, 10), null),
              ],
            ),
          ],
          child: MaterialApp(
            theme: appTheme(),
            home: const DashboardScreen(section: DashboardSection.map),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Zobacz wszystkie'), findsOneWidget);
      final last = find.widgetWithText(ListTile, 'Z Legnicy na Majorkę');
      expect(
        tester.getBottomLeft(last).dy,
        closeTo(tester.getTopLeft(find.byType(NavigationBar)).dy, 1),
      );
      expect(
        tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position
            .maxScrollExtent,
        0,
      );
    }
  });

  testWidgets('Auth navigation supports links and system back', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    final session = AuthSession(const FlutterSecureStorage());
    addTearDown(session.dispose);
    final client = Dio();
    final loginResponse = Completer<void>();
    var removedBerlin = false;
    final expiry = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;
    final payload = base64Url.encode(utf8.encode(jsonEncode({'exp': expiry})));
    client.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          if (options.path == '/api/trips') {
            handler.resolve(
              Response(
                requestOptions: options,
                data: [
                  if (!removedBerlin)
                    {'id': 1, 'title': 'Berlin', 'startDate': '2025-11-02'},
                  {'id': 2, 'title': 'Legnica', 'startDate': '2026-03-10'},
                  {'id': 3, 'title': 'Opole', 'startDate': '2026-02-01'},
                  {'id': 4, 'title': 'Sopot', 'startDate': '2026-01-15'},
                ],
              ),
            );
            return;
          }
          if (options.path == '/api/trips/1') {
            if (options.method == 'DELETE') {
              removedBerlin = true;
              handler.resolve(
                Response(requestOptions: options, statusCode: 204),
              );
            } else {
              handler.resolve(
                Response(
                  requestOptions: options,
                  data: {
                    'id': 1,
                    'title': 'Berlin',
                    'startDate': '2025-11-02',
                    'points': [
                      {'orderIndex': 1, 'name': 'Berlin'},
                      {'orderIndex': 0, 'name': 'Poznań', 'countryCode': 'PL'},
                    ],
                    'segments': [
                      {
                        'fromPointOrderIndex': 0,
                        'toPointOrderIndex': 1,
                        'transportType': 'TRAIN',
                      },
                    ],
                  },
                ),
              );
            }
            return;
          }
          if (options.path.startsWith('/api/trips/')) {
            handler.resolve(
              Response(
                requestOptions: options,
                data: {
                  'id': int.parse(options.path.split('/').last),
                  'title': 'Podróż',
                  'startDate': '2026-01-15',
                  'points': [],
                  'segments': [],
                },
              ),
            );
            return;
          }
          await loginResponse.future;
          expect(options.path, '/api/auth/login');
          expect(options.data, {
            'usernameOrEmail': 'anna',
            'password': 'test123',
          });
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: {'token': 'header.$payload.signature'},
            ),
          );
        },
      ),
    );
    final router = createAppRouter(
      session: session,
      initialLocation: AppRoutes.dashboard,
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authSessionProvider.overrideWithValue(session),
          apiClientProvider.overrideWithValue(client),
        ],
        child: TravelJournalApp(router: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );

    await tester.tap(find.widgetWithText(TextButton, 'Utwórz konto'));
    await tester.pumpAndSettle();
    expect(find.byType(RegisterScreen), findsOneWidget);

    await tester.ensureVisible(find.widgetWithText(TextButton, 'Zaloguj się'));
    await tester.tap(find.widgetWithText(TextButton, 'Zaloguj się'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(router.canPop(), isFalse);

    await tester.tap(find.widgetWithText(TextButton, 'Utwórz konto'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'anna');
    await tester.enterText(find.byType(TextField).last, 'test123');
    await tester.tap(find.widgetWithText(FilledButton, 'Zaloguj się'));
    await tester.pump();
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Utwórz konto'))
          .onPressed,
      isNull,
    );
    loginResponse.complete();
    await tester.pumpAndSettle();
    expect(find.byType(DashboardScreen), findsOneWidget);
    expect(find.byType(LoginScreen), findsNothing);
    expect(router.routeInformationProvider.value.uri.path, AppRoutes.dashboard);
    final restored = AuthSession(const FlutterSecureStorage());
    await restored.restore();
    expect(restored.token, session.token);
    restored.dispose();
    expect(find.text('Mapa podróży'), findsOneWidget);
    expect(find.text('Legnica'), findsOneWidget);
    expect(find.text('Opole'), findsOneWidget);
    expect(find.text('Sopot'), findsOneWidget);
    expect(find.text('Berlin'), findsNothing);
    await tester.tap(find.text('Zobacz wszystkie'));
    await tester.pumpAndSettle();
    expect(find.text('Dziennik podróży'), findsOneWidget);
    expect(find.text('Berlin'), findsOneWidget);
    await tester.tap(find.text('Berlin'));
    await tester.pumpAndSettle();
    expect(
      tester.getCenter(find.text('Poznań')).dy,
      lessThan(tester.getCenter(find.text('Pociąg')).dy),
    );
    expect(
      tester.getCenter(find.text('Pociąg')).dy,
      lessThan(tester.getCenter(find.text('Berlin').last).dy),
    );
    expect(find.text('Pociąg'), findsOneWidget);
    expect(find.text('PL'), findsOneWidget);
    expect(find.image(const AssetImage('assets/flags/pl.png')), findsOneWidget);
    final deleteTrip = find.text('Usuń podróż');
    await tester.ensureVisible(deleteTrip);
    await tester.tap(deleteTrip);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Anuluj'));
    await tester.pumpAndSettle();
    expect(removedBerlin, isFalse);
    await tester.tap(deleteTrip);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Usuń'));
    await tester.pumpAndSettle();
    expect(removedBerlin, isTrue);
    expect(find.text('Dziennik podróży'), findsOneWidget);
    expect(find.text('Berlin'), findsNothing);
    await tester.tap(find.text('Mapa').last);
    await tester.pumpAndSettle();
    expect(find.text('Ostatnie podróże'), findsOneWidget);
    expect(find.text('Zobacz wszystkie'), findsNothing);
    await tester.tap(find.text('Dziennik').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dodaj'));
    await tester.pumpAndSettle();
    expect(find.text('Dodaj podróż'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Dziennik podróży'), findsOneWidget);
    await tester.tap(find.byTooltip('Moje konto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wyloguj się'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(
      await const FlutterSecureStorage().read(key: 'access_token'),
      isNull,
    );
    expect(router.canPop(), isFalse);
  });

  testWidgets('Expired sessions are rejected on restart', (tester) async {
    final payload = base64Url.encode(utf8.encode('{"exp":1}'));
    FlutterSecureStorage.setMockInitialValues({
      'access_token': 'header.$payload.signature',
    });
    final session = AuthSession(const FlutterSecureStorage());
    addTearDown(session.dispose);
    await session.restore();
    expect(session.token, isNull);
    expect(
      await const FlutterSecureStorage().read(key: 'access_token'),
      isNull,
    );
  });

  testWidgets('Only rejection of the current token clears the session', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    final session = AuthSession(const FlutterSecureStorage());
    addTearDown(session.dispose);
    final exp = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;
    final payload = base64Url.encode(utf8.encode(jsonEncode({'exp': exp})));
    final token = 'header.$payload.current';
    await session.save(token);
    await session.invalidate('header.$payload.previous');
    expect(session.token, token);
    await session.invalidate(token);
    expect(session.token, isNull);
    expect(
      await const FlutterSecureStorage().read(key: 'access_token'),
      isNull,
    );
  });

  testWidgets(
    'Registration retains the form after 400 and returns to login after 201',
    (tester) async {
      final session = AuthSession(const FlutterSecureStorage());
      addTearDown(session.dispose);
      final router = createAppRouter(
        session: session,
        initialLocation: AppRoutes.register,
      );
      addTearDown(router.dispose);
      final client = Dio();
      var attempts = 0;
      client.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            attempts++;
            expect(request.method, 'POST');
            expect(request.path, '/api/auth/register');
            expect(request.data, {
              'username': attempts == 1 ? 'anna' : 'anna2',
              'email': 'anna@example.test',
              'password': 'test123',
            });
            if (attempts == 1) {
              handler.reject(
                DioException.badResponse(
                  statusCode: 400,
                  requestOptions: request,
                  response: Response(requestOptions: request, statusCode: 400),
                ),
              );
            } else {
              handler.resolve(
                Response(
                  requestOptions: request,
                  statusCode: 201,
                  data: 'Rejestracja przebiegła pomyślnie',
                ),
              );
            }
          },
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            apiClientProvider.overrideWithValue(client),
            authSessionProvider.overrideWithValue(session),
          ],
          child: TravelJournalApp(router: router),
        ),
      );
      await tester.pumpAndSettle();
      final fields = find.byType(TextField);
      final values = ['anna', 'anna@example.test', 'test123', 'test123'];
      for (var i = 0; i < values.length; i++) {
        await tester.ensureVisible(fields.at(i));
        await tester.enterText(fields.at(i), values[i]);
        await tester.pumpAndSettle();
      }
      final submit = find.widgetWithText(FilledButton, 'Utwórz konto');
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.textContaining('mogą być już zajęte'), findsOneWidget);
      await tester.ensureVisible(fields.first);
      await tester.enterText(fields.first, 'anna2');
      await tester.pumpAndSettle();
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(attempts, 2);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(
        find.text('Konto utworzone. Możesz się zalogować.'),
        findsOneWidget,
      );
      expect(session.token, isNull);
    },
  );

  testWidgets('Registration opened directly can return to login', (
    tester,
  ) async {
    final session = AuthSession(const FlutterSecureStorage());
    addTearDown(session.dispose);
    final router = createAppRouter(
      session: session,
      initialLocation: AppRoutes.register,
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(child: TravelJournalApp(router: router)),
    );
    await tester.pumpAndSettle();

    expect(find.byType(RegisterScreen), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );

    await tester.ensureVisible(find.widgetWithText(TextButton, 'Zaloguj się'));
    await tester.tap(find.widgetWithText(TextButton, 'Zaloguj się'));
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(router.routeInformationProvider.value.uri.path, AppRoutes.login);
    expect(tester.takeException(), isNull);
  });
}
