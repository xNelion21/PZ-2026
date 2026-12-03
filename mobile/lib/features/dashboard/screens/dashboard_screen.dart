import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/auth/auth_session.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        actions: [
          TextButton(
            onPressed: () async {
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
            child: const Text('Wyloguj się'),
          ),
        ],
        title: const Text('Panel główny'),
      ),
      body: const SizedBox.expand(),
    );
  }
}
