import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'routes/router.dart';
import 'services/consent_service.dart';
import 'services/photo_validation_service.dart';
import 'services/registration_draft_provider.dart';
import 'services/student_api_service.dart';
import 'utils/constants.dart';

class StudentEnrolmentApp extends StatelessWidget {
  final StudentApiService? apiService;
  final PhotoValidationService? photoValidationService;

  const StudentEnrolmentApp({
    super.key,
    this.apiService,
    this.photoValidationService,
  });

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<StudentApiService>(
          create: (_) => apiService ?? StudentApiService(),
        ),
        ChangeNotifierProvider<ConsentService>(
          create: (_) => ConsentService(),
        ),
        ChangeNotifierProvider<RegistrationDraftProvider>(
          create: (_) => RegistrationDraftProvider(),
        ),
        Provider<PhotoValidationService>(
          create: (_) => photoValidationService ?? PhotoValidationService(),
          dispose: (_, service) => service.dispose(),
        ),
      ],
      child: MaterialApp(
        title: 'Contineo Student App (WP1)',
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
            centerTitle: false,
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
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: kPrimaryColor, width: 1.8),
            ),
          ),
          elevatedButtonTheme: ElevatedButtonThemeData(
            style: ElevatedButton.styleFrom(
              backgroundColor: kPrimaryColor,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(50),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              textStyle: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        initialRoute: Routes.login,
        onGenerateRoute: RouterGenerator.generateRoute,
      ),
    );
  }
}
