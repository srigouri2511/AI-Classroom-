import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'screens/faculty_login_screen.dart';
import 'services/classroom_face_service.dart';
import 'services/faculty_api_service.dart';
import 'utils/constants.dart';

void main() {
  runApp(const FacultyAttendanceApp());
}

class FacultyAttendanceApp extends StatelessWidget {
  final FacultyApiService? apiService;
  final ClassroomFaceService? faceService;

  const FacultyAttendanceApp({
    super.key,
    this.apiService,
    this.faceService,
  });

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<FacultyApiService>(
          create: (_) => apiService ?? FacultyApiService(),
        ),
        Provider<ClassroomFaceService>(
          create: (_) => faceService ?? ClassroomFaceService(),
          dispose: (_, service) => service.dispose(),
        ),
      ],
      child: MaterialApp(
        title: 'Contineo Faculty App (WP2)',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          scaffoldBackgroundColor: kBackgroundColor,
          colorScheme: ColorScheme.fromSeed(
            seedColor: kPrimaryColor,
            primary: kPrimaryColor,
            secondary: kAccentColor,
          ),
          appBarTheme: const AppBarTheme(
            backgroundColor: Colors.white,
            foregroundColor: kTextPrimary,
            elevation: 0,
          ),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
            ),
          ),
          elevatedButtonTheme: ElevatedButtonThemeData(
            style: ElevatedButton.styleFrom(
              backgroundColor: kPrimaryColor,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              textStyle: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        home: const FacultyLoginScreen(),
      ),
    );
  }
}
