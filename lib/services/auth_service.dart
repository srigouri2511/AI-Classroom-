/// What the login screen needs from the backend.
///
/// The Contineo sandbox API details are handed out in week 2 of the
/// programme, so nothing here pretends to talk to a real server yet.
/// When the API is available, implement [AuthService] against it and pass
/// it to LoginScreen in main.dart. The screen itself does not change.
abstract class AuthService {
  /// Signs the user in with their Contineo credentials.
  ///
  /// Throws [AuthException] when sign-in fails.
  Future<AuthSession> login({
    required String username,
    required String password,
  });
}

/// Result of a successful sign-in.
///
/// Only the token is kept for now. Add the user's name and role
/// (student / faculty) once the real API response is known.
class AuthSession {
  const AuthSession({required this.accessToken});

  final String accessToken;
}

enum AuthFailure { invalidCredentials, network, server, notConnected }

class AuthException implements Exception {
  const AuthException(this.failure);

  final AuthFailure failure;

  /// Text shown to the user on the login screen.
  String get message {
    switch (failure) {
      case AuthFailure.invalidCredentials:
        return 'The username or password is incorrect. Please check and try again.';
      case AuthFailure.network:
        return 'Could not reach Contineo. Check your internet connection and try again.';
      case AuthFailure.server:
        return 'Contineo is not responding right now. Please try again in a few minutes.';
      case AuthFailure.notConnected:
        return 'Sign-in is not connected to Contineo yet.';
    }
  }
}

/// The real Contineo login. Not implemented until the sandbox API is available.
class ContineoAuthService implements AuthService {
  const ContineoAuthService();

  @override
  Future<AuthSession> login({
    required String username,
    required String password,
  }) async {
    // TODO(contineo-api): replace this with the real call once the sandbox
    // API access is received:
    //   1. Send the username and password to the Contineo login endpoint.
    //   2. Success: return AuthSession(accessToken: ...).
    //   3. Wrong credentials (e.g. HTTP 401): throw AuthException(invalidCredentials).
    //   4. No connection / timeout: throw AuthException(network).
    //   5. Server error (HTTP 5xx): throw AuthException(server).
    throw const AuthException(AuthFailure.notConnected);
  }
}
