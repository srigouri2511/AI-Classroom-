# Contineo Attendance: Login Screen

Login screen for the AI-Based Classroom Attendance app (Contineo internship
programme 2026). Built with Flutter, the mobile stack suggested in the briefing.

Built so far: the login screen, and what the briefing says comes straight
after it in WP1 (student enrolment app): consent, camera access, and 2 to 3
guided selfies with quality checks.

```
Login -> Consent -> Camera permission -> 2 to 3 guided selfies -> done
              \-> "I do not agree" -> marked manually by faculty
```

NOT built yet: sending the selfies anywhere (recognition engine, WP3, and the
API, WP4), role-based routing (faculty capture screen, WP2), and the real
Contineo login (waiting for the sandbox API).

## Run

The `android/` folder is not included. Generate it once from this folder:

```bash
flutter create --platforms=android --project-name contineo_attendance .
rm -f test/widget_test.dart   # flutter create adds a sample test that does not apply here
./tool/add_android_camera_permission.sh   # adds the CAMERA permission to the manifest
flutter pub get
flutter run
```

Run the tests:

```bash
flutter test
flutter analyze
```

## Structure

```
lib/
  main.dart                    app entry, theme, shows the login screen
  theme/app_theme.dart         colours and input/button styling
  services/auth_service.dart   AuthService interface + ContineoAuthService (TODO)
  services/camera_service.dart SelfieCamera interface + DeviceSelfieCamera (camera plugin)
  services/selfie_quality.dart on-device checks: resolution, brightness, sharpness
  screens/login_screen.dart    the login screen
  screens/consent_screen.dart  consent text, tick box, agree / decline
  screens/selfie_capture_screen.dart  camera permission states, oval guide, 2-3 selfies
  screens/enrolment_result_screen.dart placeholder end page
  widgets/message_banner.dart  red message box
tool/
  add_android_camera_permission.sh  adds CAMERA to AndroidManifest.xml (safe to re-run)
test/
  login_screen_test.dart       validation, loading, error and success tests
  consent_screen_test.dart     tick box gating, agree, decline
  selfie_capture_screen_test.dart  permission denied/retry, quality rejection, 2-3 selfies
  selfie_quality_test.dart     the quality checks on generated images
```

## Camera and privacy (from the briefing)

* Consent comes before the camera is opened. The consent wording in
  `consent_screen.dart` is DRAFT text based on the briefing; Contineo must
  approve the final wording (and bump `consentVersion`).
* Selfies are held in memory only. The camera plugin's temporary file is deleted
  as soon as it is read, and leaving the screen discards the selfies.
* No microphone is requested.

## Known gaps

* The quality checks do not yet check that exactly one face is in the frame.
  That needs the face detector chosen for WP3 (briefing suggests YuNet).
  `selfie_quality.dart` says where to add it.
* The brightness and sharpness limits in `QualityThresholds` are starting
  guesses. Tune them on real phone selfies.
* If the user blocks the camera permanently, the app can only tell them to
  enable it in phone Settings (it does not open Settings for them).
* Nothing here has been run on a device yet.

## Connecting the real Contineo login

`ContineoAuthService.login()` in `lib/services/auth_service.dart` is the only
place to change. It currently throws "Sign-in is not connected to Contineo yet."
because the sandbox API details are not available yet. The TODO there lists the
steps and which failure to throw for each case.
