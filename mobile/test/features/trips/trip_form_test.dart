import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pz_mobile/app.dart';
import 'package:pz_mobile/core/auth/auth_session.dart';
import 'package:pz_mobile/core/network/api_client_provider.dart';
import 'package:pz_mobile/routing/app_router.dart';
import 'package:pz_mobile/routing/app_routes.dart';

class _SignedInSession extends AuthSession {
  _SignedInSession() : super(const FlutterSecureStorage());

  @override
  String get token => 'test';
}

void main() {
  late List<RequestOptions> writes;
  late Map<String, dynamic> trip;
  late bool failSave;

  Future<void> start(
    WidgetTester tester, {
    String path = AppRoutes.dashboard,
  }) async {
    writes = [];
    failSave = false;
    trip = {
      'id': 42,
      'title': 'Mazury',
      'description': 'Rejs',
      'startDate': '2026-07-12',
      'endDate': '2026-07-15',
      'points': [],
      'segments': [],
    };
    final session = _SignedInSession();
    addTearDown(session.dispose);
    final client = Dio();
    client.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          final list = request.path == '/api/trips';
          if (request.method != 'GET') {
            writes.add(request);
            if (failSave) {
              handler.reject(DioException(requestOptions: request));
              return;
            }
            trip = {...trip, ...request.data as Map<String, dynamic>};
          }
          handler.resolve(
            Response(
              requestOptions: request,
              data: list && request.method == 'GET' ? [trip] : trip,
              statusCode: request.method == 'POST' ? 201 : 200,
            ),
          );
        },
      ),
    );
    final router = createAppRouter(session: session, initialLocation: path);
    addTearDown(router.dispose);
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
  }

  Future<void> tap(WidgetTester tester, String label) async {
    final target = find.text(label);
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> pick(WidgetTester tester, String label, int day) async {
    await tap(tester, label);
    await tap(tester, '$day');
    await tap(tester, 'OK');
  }

  testWidgets(
    'Creates a one-day trip, validates required fields and refreshes the list',
    (tester) async {
      await start(tester);
      await tap(tester, 'Dodaj');
      await tester.enterText(find.byType(TextField).first, '   ');
      await tap(tester, 'Zapisz podróż');
      expect(writes, isEmpty);
      expect(find.text('Podaj nazwę podróży.'), findsOneWidget);
      expect(find.text('Wybierz datę podróży.'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, '  Toruń  ');
      await pick(tester, 'Data podróży', 12);
      await tap(tester, 'Zapisz podróż');
      final request = writes.single;
      expect(request.method, 'POST');
      expect(request.path, '/api/trips');
      expect(request.data['title'], 'Toruń');
      expect(request.data['description'], isNull);
      expect(request.data['startDate'], endsWith('-12'));
      expect(request.data['endDate'], request.data['startDate']);
      expect(request.data['points'], isEmpty);
      expect(request.data['segments'], isEmpty);
      expect(find.text('Szczegóły podróży'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Mapa podróży'), findsOneWidget);
      expect(find.text('Toruń'), findsOneWidget);
    },
  );

  testWidgets(
    'Range blocks an earlier end and keeps input after a failed POST',
    (tester) async {
      await start(tester, path: AppRoutes.newTrip);
      await tester.enterText(find.byType(TextField).first, 'Góry');
      await tap(tester, 'Zakres dat');
      await pick(tester, 'Początek', 10);
      await tap(tester, 'Zapisz podróż');
      expect(find.text('Wybierz datę zakończenia.'), findsOneWidget);
      await pick(tester, 'Koniec', 13);
      await pick(tester, 'Początek', 15);
      await tap(tester, 'Zapisz podróż');
      expect(find.textContaining('Koniec nie może'), findsOneWidget);
      expect(writes, isEmpty);
      await pick(tester, 'Koniec', 18);
      await tester.enterText(find.byType(TextField).last, 'Tatry');
      failSave = true;
      await tap(tester, 'Zapisz podróż');
      expect(find.textContaining('Nie udało się zapisać'), findsOneWidget);
      expect(find.text('Tatry'), findsOneWidget);
      failSave = false;
      await tap(tester, 'Zapisz podróż');
      expect(writes.last.data['startDate'], endsWith('-15'));
      expect(writes.last.data['endDate'], endsWith('-18'));
      expect(writes.last.data['description'], 'Tatry');
      expect(find.text('Góry'), findsOneWidget);
    },
  );

  testWidgets('Back protects unsaved changes and ignores reverted edits', (
    tester,
  ) async {
    await start(tester);
    await tap(tester, 'Dodaj');
    await tester.enterText(find.byType(TextField).first, 'Szkic');
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tap(tester, 'Wróć do formularza');
    expect(find.text('Szkic'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tap(tester, 'Odrzuć');
    expect(find.text('Mapa podróży'), findsOneWidget);
    await tap(tester, 'Dodaj');
    await tester.enterText(find.byType(TextField).first, 'Szkic');
    await tester.enterText(find.byType(TextField).first, '');
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Mapa podróży'), findsOneWidget);
    expect(writes, isEmpty);
  });

  testWidgets(
    'Editing loads details and refreshes both details and dashboard',
    (tester) async {
      await start(tester);
      await tap(tester, 'Mazury');
      await tester.tap(find.byTooltip('Edytuj podróż'));
      await tester.pumpAndSettle();
      expect(find.text('Rejs'), findsOneWidget);
      expect(find.text('12.07.2026'), findsOneWidget);
      expect(find.text('15.07.2026'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'Jeziora');
      await tap(tester, 'Jeden dzień');
      await tap(tester, 'Zapisz zmiany');
      expect(writes.single.path, '/api/trips/42');
      expect(writes.single.method, 'PUT');
      expect(writes.single.data['endDate'], '2026-07-12');
      expect(find.text('Jeziora'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Jeziora'), findsOneWidget);
    },
  );

  testWidgets('Editing keeps route coordinates and transport in PUT', (
    tester,
  ) async {
    await start(tester);
    final points = [
      {'name': 'Ełk', 'latitude': 53.8, 'longitude': 22.35, 'orderIndex': 0},
      {'name': 'Pisz', 'latitude': 53.63, 'longitude': 21.8, 'orderIndex': 1},
    ];
    final segments = [
      {
        'fromPointOrderIndex': 0,
        'toPointOrderIndex': 1,
        'transportType': 'TRAIN',
      },
    ];
    trip['points'] = points;
    trip['segments'] = segments;
    final context = tester.element(find.byType(NavigationBar));
    context.push(AppRoutes.editTrip(42));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Pociągiem');
    await tap(tester, 'Zapisz zmiany');
    expect(writes.single.data['points'], points);
    expect(writes.single.data['segments'], segments);
  });
}
