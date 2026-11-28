import 'dart:async';

import 'package:contineo_attendance/screens/login_screen.dart';
import 'package:contineo_attendance/services/auth_service.dart';
import 'package:contineo_attendance/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Stand-in for the real Contineo API, used only in these tests.
class FakeAuthService implements AuthService {
  FakeAuthService({this.failure, this.gate});

  final AuthFailure? failure;
  final Completer<void>? gate; // lets a test hold the request "in flight"

  int calls = 0;
  String? lastUsername;
  String? lastPassword;

  @override
  Future<AuthSession> login({
    required String username,
    required String password,
  }) async {
    calls++;
    lastUsername = username;
    lastPassword = password;
    if (gate != null) await gate!.future;
    if (failure != null) throw AuthException(failure!);
    return const AuthSession(accessToken: 'test-token');
  }
}

void main() {
  AuthSession? signedIn;

  setUp(() => signedIn = null);

  Future<void> pumpLogin(WidgetTester tester, AuthService service) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: LoginScreen(
          authService: service,
          onLoginSuccess: (session) => signedIn = session,
        ),
      ),
    );
  }

  final usernameField = find.byType(TextFormField).at(0);
  final passwordField = find.byType(TextFormField).at(1);
  final signInButton = find.widgetWithText(FilledButton, 'Sign in');

  testWidgets('shows required-field messages and does not call the service',
      (tester) async {
    final service = FakeAuthService();
    await pumpLogin(tester, service);

    await tester.tap(signInButton);
    await tester.pump();

    expect(find.text('Enter your Contineo username.'), findsOneWidget);
    expect(find.text('Enter your password.'), findsOneWidget);
    expect(service.calls, 0);
  });

  testWidgets('a username with only spaces is rejected', (tester) async {
    final service = FakeAuthService();
    await pumpLogin(tester, service);

    await tester.enterText(usernameField, '   ');
    await tester.enterText(passwordField, 'secret');
    await tester.tap(signInButton);
    await tester.pump();

    expect(find.text('Enter your Contineo username.'), findsOneWidget);
    expect(service.calls, 0);
  });

  testWidgets('valid details are sent (username trimmed) and success is reported',
      (tester) async {
    final service = FakeAuthService();
    await pumpLogin(tester, service);

    await tester.enterText(usernameField, '  student01 ');
    await tester.enterText(passwordField, 'secret');
    await tester.tap(signInButton);
    await tester.pumpAndSettle();

    expect(service.calls, 1);
    expect(service.lastUsername, 'student01');
    expect(service.lastPassword, 'secret');
    expect(signedIn?.accessToken, 'test-token');
  });

  testWidgets('wrong credentials show an error message', (tester) async {
    final service = FakeAuthService(failure: AuthFailure.invalidCredentials);
    await pumpLogin(tester, service);

    await tester.enterText(usernameField, 'student01');
    await tester.enterText(passwordField, 'wrong');
    await tester.tap(signInButton);
    await tester.pumpAndSettle();

    expect(
      find.text(const AuthException(AuthFailure.invalidCredentials).message),
      findsOneWidget,
    );
    expect(signedIn, isNull);
  });

  testWidgets('shows a loading state and ignores a second tap', (tester) async {
    final gate = Completer<void>();
    final service = FakeAuthService(gate: gate);
    await pumpLogin(tester, service);

    await tester.enterText(usernameField, 'student01');
    await tester.enterText(passwordField, 'secret');
    await tester.tap(signInButton);
    await tester.pump();

    expect(find.text('Signing in…'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Signing in…'));
    await tester.pump();
    expect(service.calls, 1);

    gate.complete();
    await tester.pumpAndSettle();

    expect(find.text('Sign in'), findsOneWidget);
    expect(signedIn, isNotNull);
  });

  testWidgets('password can be shown and hidden', (tester) async {
    await pumpLogin(tester, FakeAuthService());

    bool obscured() =>
        tester.widget<EditableText>(find.byType(EditableText).at(1)).obscureText;

    expect(obscured(), isTrue);
    await tester.tap(find.byTooltip('Show password'));
    await tester.pump();
    expect(obscured(), isFalse);
    await tester.tap(find.byTooltip('Hide password'));
    await tester.pump();
    expect(obscured(), isTrue);
  });

  testWidgets('the real service reports that Contineo is not connected yet',
      (tester) async {
    await pumpLogin(tester, const ContineoAuthService());

    await tester.enterText(usernameField, 'student01');
    await tester.enterText(passwordField, 'secret');
    await tester.tap(signInButton);
    await tester.pumpAndSettle();

    expect(find.text('Sign-in is not connected to Contineo yet.'),
        findsOneWidget);
    expect(signedIn, isNull);
  });
}
