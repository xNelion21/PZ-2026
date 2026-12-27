import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/auth_session.dart';
import '../../../routing/app_routes.dart';
import '../../trips/trip_list.dart';

enum DashboardSection {
  map('Mapa', 'Mapa podróży', Icons.map_outlined),
  trips('Dziennik', 'Dziennik podróży', Icons.menu_book_outlined),
  add('Dodaj', 'Dodaj podróż', Icons.add),
  stats('Statystyki', 'Statystyki podróży', Icons.bar_chart_outlined),
  discover('Odkrywaj', 'Odkrywaj podróżników', Icons.explore_outlined);

  const DashboardSection(this.label, this.heading, this.icon);
  final String label;
  final String heading;
  final IconData icon;

  static DashboardSection fromName(String? name) =>
      values.where((section) => section.name == name).firstOrNull ?? map;
}

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key, required this.section});

  final DashboardSection section;

  void _select(BuildContext context, DashboardSection next) {
    if (next == section) return;
    final uri = Uri(
      path: AppRoutes.dashboard,
      queryParameters: next == DashboardSection.map ? null : {'tab': next.name},
    );
    if (next == DashboardSection.add) {
      context.push(uri.toString());
    } else {
      context.go(uri.toString());
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final gutter = MediaQuery.sizeOf(context).width <= 355 ? 20.0 : 24.0;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 488),
            child: ListView(
              padding: const EdgeInsets.only(top: 12, bottom: 24),
              children: [
                Padding(
                  padding: EdgeInsets.only(left: gutter, right: gutter - 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            section.heading,
                            style: theme.textTheme.headlineMedium,
                          ),
                        ),
                      ),
                      PopupMenuButton<String>(
                        tooltip: 'Moje konto',
                        icon: const Icon(Icons.person_outline),
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'logout',
                            child: Text('Wyloguj się'),
                          ),
                        ],
                        onSelected: (_) async {
                          try {
                            await ref.read(authSessionProvider).logout();
                          } catch (_) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Nie udało się wylogować. Spróbuj ponownie.',
                                  ),
                                ),
                              );
                            }
                          }
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (section == DashboardSection.map) ...[
                  Stack(
                    children: [
                      Image.asset(
                        'assets/dashboard/europe.png',
                        width: double.infinity,
                        height: (MediaQuery.sizeOf(context).height * .28).clamp(
                          150,
                          245,
                        ),
                        fit: BoxFit.cover,
                        semanticLabel: 'Mapa poglądowa Europy',
                      ),
                      const Positioned(
                        right: 6,
                        bottom: 4,
                        child: ColoredBox(
                          color: Color(0xFFFFFEF9),
                          child: Padding(
                            padding: EdgeInsets.symmetric(horizontal: 4),
                            child: Text(
                              'Natural Earth',
                              style: TextStyle(fontSize: 10),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(gutter, 24, gutter, 6),
                    child: Semantics(
                      header: true,
                      child: Text(
                        'Ostatnie podróże',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: gutter),
                  child:
                      section == DashboardSection.map ||
                          section == DashboardSection.trips
                      ? TripList(recent: section == DashboardSection.map)
                      : Text(
                          switch (section) {
                            DashboardSection.add =>
                              'Formularz podróży nie jest jeszcze dostępny.',
                            DashboardSection.stats =>
                              'Statystyki nie są jeszcze dostępne.',
                            DashboardSection.discover =>
                              'Katalog profili nie jest jeszcze dostępny.',
                            _ => '',
                          },
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: theme.colorScheme.outline)),
        ),
        child: NavigationBar(
          height: 72,
          backgroundColor: Colors.transparent,
          indicatorColor: const Color(0xFFE7EFE3),
          selectedIndex: section.index,
          onDestinationSelected: (index) =>
              _select(context, DashboardSection.values[index]),
          destinations: [
            for (final item in DashboardSection.values)
              NavigationDestination(
                label: item.label,
                icon: item == DashboardSection.add
                    ? DecoratedBox(
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3,
                          ),
                          child: Icon(
                            item.icon,
                            color: theme.colorScheme.onPrimary,
                          ),
                        ),
                      )
                    : Icon(item.icon),
              ),
          ],
        ),
      ),
    );
  }
}
