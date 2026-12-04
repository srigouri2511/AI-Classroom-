import 'package:flutter/material.dart';
import '../screens/capture_photos_screen.dart';
import '../screens/review_and_submit_screen.dart';
import '../screens/student_login_screen.dart';
import '../screens/student_profile_screen.dart';
import '../screens/student_registration_screen.dart';

class Routes {
  static const String login = '/';
  static const String register = '/register';
  static const String capturePhotos = '/capture-photos';
  static const String reviewSubmit = '/review-submit';
  static const String profile = '/profile';
}

class RouterGenerator {
  static Route<dynamic> generateRoute(RouteSettings settings) {
    switch (settings.name) {
      case Routes.login:
        return MaterialPageRoute(builder: (_) => const StudentLoginScreen());
      case Routes.register:
        return MaterialPageRoute(
          builder: (_) => const StudentRegistrationScreen(),
        );
      case Routes.capturePhotos:
        return MaterialPageRoute(builder: (_) => const CapturePhotosScreen());
      case Routes.reviewSubmit:
        return MaterialPageRoute(
          builder: (_) => const ReviewAndSubmitScreen(),
        );
      case Routes.profile:
        return MaterialPageRoute(builder: (_) => const StudentProfileScreen());
      default:
        return MaterialPageRoute(
          builder: (_) => const Scaffold(
            body: Center(child: Text('Route not found')),
          ),
        );
    }
  }
}
