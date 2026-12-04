import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ConsentService extends ChangeNotifier {
  bool _granted = false;
  DateTime? _timestamp;

  bool get granted => _granted;
  DateTime? get timestamp => _timestamp;

  Future<void> giveConsent() async {
    _granted = true;
    _timestamp = DateTime.now();
    // Persist locally for the session
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('consentGranted', true);
    await prefs.setString('consentTimestamp', _timestamp!.toIso8601String());
    notifyListeners();
  }

  Future<void> declineConsent() async {
    _granted = false;
    _timestamp = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('consentGranted');
    await prefs.remove('consentTimestamp');
    notifyListeners();
  }

  Future<void> loadFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    _granted = prefs.getBool('consentGranted') ?? false;
    final ts = prefs.getString('consentTimestamp');
    _timestamp = ts != null ? DateTime.tryParse(ts) : null;
    notifyListeners();
  }
}
