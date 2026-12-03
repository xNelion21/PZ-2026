import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_session.dart';
import '../../core/network/api_client_provider.dart';

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(
    ref.watch(apiClientProvider),
    ref.watch(authSessionProvider),
  ),
);

class AuthRepository {
  AuthRepository(this._client, this._session);
  final Dio _client;
  final AuthSession _session;

  Future<void> login(String identifier, String password) async {
    final response = await _client.post<dynamic>(
      '/api/auth/login',
      options: Options(extra: {'requiresAuth': false}),
      data: {'usernameOrEmail': identifier.trim(), 'password': password},
    );
    final body = response.data;
    if (body is! Map || body['token'] is! String) {
      throw const FormatException('Missing JWT');
    }
    await _session.save(body['token'] as String);
  }

  Future<void> register(String username, String email, String password) async {
    await _client.post<dynamic>(
      '/api/auth/register',
      options: Options(extra: {'requiresAuth': false}),
      data: {
        'username': username.trim(),
        'email': email.trim(),
        'password': password,
      },
    );
  }
}

String authErrorMessage(Object error, {required bool registering}) {
  if (error is DioException) {
    final status = error.response?.statusCode;
    if (status == 401 && !registering) {
      return 'Niepoprawna nazwa użytkownika, e-mail lub hasło.';
    }
    if (status == 400 && registering) {
      return 'Sprawdź dane. Nazwa użytkownika lub adres e-mail mogą być już zajęte.';
    }
    if (status == null) {
      return 'Nie udało się połączyć z serwerem. Sprawdź połączenie i spróbuj ponownie.';
    }
  }
  return registering
      ? 'Nie udało się utworzyć konta. Spróbuj ponownie.'
      : 'Nie udało się zalogować. Spróbuj ponownie.';
}
