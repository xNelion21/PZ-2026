import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth_repository.dart';

import '../../../routing/app_routes.dart';
import '../widgets/auth_scaffold.dart';
import '../widgets/auth_switch.dart';
import '../widgets/auth_text_field.dart';
import '../widgets/auth_trail.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key, required this.claimTrailAnimation});

  final bool Function() claimTrailAnimation;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  String _identifier = '';
  String _password = '';
  String? _error;
  bool _busy = false;

  Future<void> _submit() async {
    if (_busy) return;
    if (_identifier.trim().isEmpty || _password.trim().isEmpty) {
      setState(() => _error = 'Podaj nazwę użytkownika lub e-mail oraz hasło.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authRepositoryProvider).login(_identifier, _password);
    } catch (error) {
      if (mounted) {
        setState(() => _error = authErrorMessage(error, registering: false));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'Zaloguj się',
      subtitle: 'Wróć do swoich miejsc i tras.',
      children: [
        AuthTextField(
          onChanged: (value) => _identifier = value,
          label: 'Nazwa użytkownika lub e-mail',
          hint: 'anna@example.com',
          keyboardType: TextInputType.emailAddress,
        ),
        const SizedBox(height: 21),
        AuthTextField(
          onChanged: (value) => _password = value,
          label: 'Hasło',
          hint: 'Wpisz hasło',
          isPassword: true,
          textInputAction: TextInputAction.done,
        ),
        const SizedBox(height: 26),
        if (_error != null)
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: Text(_busy ? 'Logowanie…' : 'Zaloguj się'),
        ),
        AuthSwitch(
          prompt: 'Nie masz jeszcze konta?',
          label: 'Utwórz konto',
          onPressed: _busy ? null : () => context.push(AppRoutes.register),
        ),
        AuthTrail(claimAnimation: widget.claimTrailAnimation),
      ],
    );
  }
}
