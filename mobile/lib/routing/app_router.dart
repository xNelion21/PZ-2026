import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/screens/login_screen.dart';
import '../features/auth/screens/register_screen.dart';
import '../features/dashboard/screens/dashboard_screen.dart';
import '../core/auth/auth_session.dart';
import '../features/trips/trip_map.dart';
import '../features/trips/trips_overview_map.dart';
import '../features/trips/trip_details.dart';
import '../features/trips/trip_details_screen.dart';
import '../features/trips/trip_form_screen.dart';
import 'app_routes.dart';

GoRouter createAppRouter({
  required AuthSession session,
  String initialLocation = AppRoutes.login,
}) {
  var hasPlayedAuthTrail = false;
  bool claimAuthTrailAnimation() {
    if (hasPlayedAuthTrail) return false;
    hasPlayedAuthTrail = true;
    return true;
  }

  return GoRouter(
    initialLocation: initialLocation,
    refreshListenable: session,
    redirect: (context, state) {
      final path = state.matchedLocation;
      final public = path == AppRoutes.login || path == AppRoutes.register;
      if (session.token == null && !public) return AppRoutes.login;
      if (session.token != null && (public || path == '/')) {
        return AppRoutes.dashboard;
      }
      if (path == AppRoutes.dashboard &&
          state.uri.queryParameters['tab'] == 'add') {
        return AppRoutes.newTrip;
      }
      return null;
    },
    routes: [
      GoRoute(path: '/', redirect: (context, state) => AppRoutes.login),
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) =>
            LoginScreen(claimTrailAnimation: claimAuthTrailAnimation),
      ),
      GoRoute(
        path: AppRoutes.register,
        builder: (context, state) => const RegisterScreen(),
      ),
      GoRoute(
        path: AppRoutes.dashboard,
        routes: [
          GoRoute(path: 'trips/new', builder: (_, _) => const TripFormScreen()),
          GoRoute(
            path: 'map',
            builder: (_, _) => Scaffold(
              appBar: AppBar(title: const Text('Mapa podróży')),
              body: const SafeArea(child: TripsOverviewMap(fullscreen: true)),
            ),
          ),
          GoRoute(
            path: 'trips/:id',
            redirect: (_, state) =>
                int.tryParse(state.pathParameters['id']!) == null
                ? AppRoutes.dashboard
                : null,
            builder: (_, state) =>
                TripDetailsScreen(id: int.parse(state.pathParameters['id']!)),
            routes: [
              GoRoute(
                path: 'edit',
                builder: (_, state) =>
                    TripFormScreen(id: int.parse(state.pathParameters['id']!)),
              ),
              GoRoute(
                path: 'map',
                builder: (_, state) => TripMapScreen(
                  id: int.parse(state.pathParameters['id']!),
                  initialLeg: state.extra is TripLeg
                      ? state.extra as TripLeg
                      : null,
                ),
              ),
            ],
          ),
        ],
        pageBuilder: (context, state) => CustomTransitionPage<void>(
          key: state.pageKey,
          transitionDuration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 220),
          reverseTransitionDuration: Duration.zero,
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            if (MediaQuery.disableAnimationsOf(context)) return child;
            return FadeTransition(
              opacity: animation.drive(CurveTween(curve: Curves.easeOut)),
              child: child,
            );
          },
          child: DashboardScreen(
            section: DashboardSection.fromName(
              state.uri.queryParameters['tab'],
            ),
          ),
        ),
      ),
    ],
  );
}
