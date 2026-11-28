import 'package:flutter/material.dart';

import 'screens/consent_screen.dart';
import 'screens/enrolment_result_screen.dart';
import 'screens/login_screen.dart';
import 'screens/selfie_capture_screen.dart';
import 'services/auth_service.dart';
import 'services/camera_service.dart';
import 'services/selfie_quality.dart';
import 'theme/app_theme.dart';

void main() {
  runApp(const ContineoAttendanceApp());
}

class ContineoAttendanceApp extends StatelessWidget {
  const ContineoAttendanceApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Contineo Attendance',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: Builder(
        builder: (context) => LoginScreen(
          authService: const ContineoAuthService(),
          onLoginSuccess: (session) {
            // TODO: choose the flow from the role returned by Contineo.
            // Students go to enrolment (below). Faculty will go to the class
            // photo capture screen (WP2) once it is built.
            _startEnrolment(context, session);
          },
        ),
      ),
    );
  }
}

/// Student enrolment: consent first, then the camera, then 2 to 3 selfies.
void _startEnrolment(BuildContext context, AuthSession session) {
  final navigator = Navigator.of(context);

  navigator.pushReplacement(
    MaterialPageRoute<void>(
      builder: (consentContext) => ConsentScreen(
        onDeclined: () {
          // Briefing: students who decline are marked manually.
          Navigator.of(consentContext).pushReplacement(
            MaterialPageRoute<void>(
              builder: (_) => const EnrolmentResultScreen(
                icon: Icons.person_outline,
                title: 'No face data will be taken',
                message: 'Your faculty will mark your attendance manually.',
              ),
            ),
          );
        },
        onAccepted: (consent) {
          // TODO(contineo-api): send `consent` (and the audit log entry) to
          // the backend before any face data is sent.

          // Created here, not inside a route builder, because builders can
          // run more than once and each run would open a new camera.
          final camera = DeviceSelfieCamera();

          Navigator.of(consentContext).pushReplacement(
            MaterialPageRoute<void>(
              builder: (captureContext) => SelfieCaptureScreen(
                camera: camera,
                qualityChecker: const BasicSelfieQualityChecker(),
                onCompleted: (selfies) {
                  // TODO(recognition-engine): send `selfies` over the API to
                  // build the face profile (embeddings only), then drop them.
                  // Until that exists they go nowhere and are discarded when
                  // this screen closes.
                  Navigator.of(captureContext).pushReplacement(
                    MaterialPageRoute<void>(
                      builder: (_) => EnrolmentResultScreen(
                        icon: Icons.check_circle_outline,
                        title: 'Selfies taken',
                        message: '${selfies.length} selfies passed the quality '
                            'checks. They are not sent anywhere yet: that '
                            'part is still to be built.',
                      ),
                    ),
                  );
                },
              ),
            ),
          );
        },
      ),
    ),
  );
}
