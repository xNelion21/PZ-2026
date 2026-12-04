import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth_repository.dart';

import '../../../routing/app_routes.dart';
import '../widgets/auth_scaffold.dart';
import '../widgets/auth_switch.dart';
import '../widgets/auth_text_field.dart';
import '../widgets/registration_trail.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  String _profileName = '';
  String _email = '';
  String _password = '';
  String _confirmation = '';
  int _stage = 0;

  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    if (_busy) return;
    final name = _profileName.trim();
    String? message;
    if (name.length < 3 || name.length > 50) {
      message = 'Nazwa profilu musi mieć od 3 do 50 znaków.';
    } else if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(_email.trim())) {
      message = 'Podaj poprawny adres e-mail.';
    } else if (_password.trim().isEmpty ||
        _password.length < 6 ||
        _password.length > 100) {
      message = 'Hasło musi mieć od 6 do 100 znaków.';
    } else if (_password != _confirmation) {
      message = 'Wpisane hasła różnią się.';
    }
    setState(() {
      _error = message;
      _busy = message == null;
    });
    if (message != null) return;
    try {
      await ref.read(authRepositoryProvider).register(name, _email, _password);
      if (!mounted) return;
      final theme = Theme.of(context);
      final colors = theme.colorScheme;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          backgroundColor: colors.primary,
          content: Row(
            children: [
              Icon(Icons.check_circle_outline, color: colors.onPrimary),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Konto utworzone. Możesz się zalogować.',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: colors.onPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      context.go(AppRoutes.login);
    } catch (error) {
      if (mounted) {
        setState(() => _error = authErrorMessage(error, registering: true));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _updateStage() {
    final stage = _profileName.trim().isEmpty
        ? 0
        : _email.trim().isEmpty
        ? 1
        : _password.isEmpty || _confirmation.isEmpty
        ? 2
        : 3;
    if (_stage != stage) setState(() => _stage = stage);
  }

  void _goToLogin(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.login);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'Utwórz konto',
      subtitle: 'Zacznij zapisywać swoje podróże.',
      isRegistration: true,
      children: [
        AuthTextField(
          label: 'Nazwa profilu',
          hint: 'Jak się nazywasz?',
          helper: 'Od 3 do 50 znaków.',
          compact: true,
          onChanged: (value) {
            _profileName = value;
            _updateStage();
          },
        ),
        const SizedBox(height: 12),
        AuthTextField(
          label: 'E-mail',
          hint: 'anna@example.com',
          keyboardType: TextInputType.emailAddress,
          compact: true,
          onChanged: (value) {
            _email = value;
            _updateStage();
          },
        ),
        const SizedBox(height: 19),
        const Divider(),
        const SizedBox(height: 20),
        AuthTextField(
          label: 'Hasło',
          hint: 'Wpisz hasło',
          isPassword: true,
          helper: 'Co najmniej 6 znaków.',
          compact: true,
          onChanged: (value) {
            _password = value;
            _updateStage();
          },
        ),
        const SizedBox(height: 12),
        AuthTextField(
          label: 'Powtórz hasło',
          hint: 'Wpisz hasło ponownie',
          isPassword: true,
          passwordName: 'powtórzone hasło',
          textInputAction: TextInputAction.done,
          compact: true,
          onChanged: (value) {
            _confirmation = value;
            _updateStage();
          },
        ),
        const SizedBox(height: 18),
        RegistrationTrail(stage: _stage),
        const SizedBox(height: 20),
        if (_error != null)
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        FilledButton(
          onPressed: _busy || _stage != 3 ? null : _submit,
          child: Text(_busy ? 'Tworzenie konta…' : 'Utwórz konto'),
        ),
        AuthSwitch(
          prompt: 'Masz już konto?',
          label: 'Zaloguj się',
          onPressed: () => _goToLogin(context),
          topSpacing: 22,
        ),
        const SizedBox(height: 6),
        Text(
          'Nowe konto ma profil publiczny.',
          textAlign: TextAlign.center,
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(fontSize: 11, height: 1.5),
        ),
      ],
    );
  }
}
