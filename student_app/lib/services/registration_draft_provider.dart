import 'package:flutter/foundation.dart';
import '../models/student_model.dart';
import '../utils/constants.dart';
import 'photo_validation_service.dart';

class RegistrationDraftProvider extends ChangeNotifier {
  static const List<String> _posePrompts = [
    'Look straight at the camera',
    'Look straight with neutral expression',
    'Turn slightly left (10-15°)',
    'Turn slightly right (10-15°)',
    'Tilt head slightly up',
    'Tilt head slightly down',
    'Look straight (natural smile)',
    'Slight left angle',
    'Slight right angle',
    'Final front-facing portrait',
  ];

  String _name = '';
  String _usn = '';
  String _email = '';
  String _password = '';
  bool _consentGranted = false;
  DateTime? _consentTimestamp;
  late List<CapturedPhotoSlot> _slots = _createEmptySlots();

  String get name => _name;
  String get usn => _usn;
  String get email => _email;
  String get password => _password;
  bool get consentGranted => _consentGranted;
  DateTime? get consentTimestamp => _consentTimestamp;
  List<CapturedPhotoSlot> get slots => List.unmodifiable(_slots);

  int get validatedCount => _slots.where((s) => s.isValidated).length;
  int get rejectedCount => _slots.where((s) => s.isRejected).length;

  /// Verifies all validated photos match each other (same student consistency).
  bool get allPhotosMatchEachOther {
    final vectors = collectedFaceVectors;
    if (vectors.length < 2) return true;
    final anchor = vectors.first;
    for (int i = 1; i < vectors.length; i++) {
      if (PhotoValidationService.cosineSimilarity(anchor, vectors[i]) < 0.65) {
        return false;
      }
    }
    return true;
  }

  bool get isReadyToSubmit =>
      _consentGranted &&
      _name.isNotEmpty &&
      _usn.isNotEmpty &&
      _email.isNotEmpty &&
      _password.isNotEmpty &&
      validatedCount == kRequiredPhotoCount &&
      allPhotosMatchEachOther;

  List<List<double>> get collectedFaceVectors => _slots
      .where((s) => s.isValidated && s.validation?.embeddingVector != null)
      .map((s) => s.validation!.embeddingVector!)
      .toList();

  static List<CapturedPhotoSlot> _createEmptySlots() {
    return List<CapturedPhotoSlot>.generate(
      kRequiredPhotoCount,
      (index) => CapturedPhotoSlot(
        index: index,
        poseInstruction: _posePrompts[index],
      ),
    );
  }

  void setStudentDetails({
    required String name,
    required String usn,
    required String email,
    required String password,
    required bool consentGranted,
  }) {
    _name = name.trim();
    _usn = usn.trim().toUpperCase();
    _email = email.trim().toLowerCase();
    _password = password;
    _consentGranted = consentGranted;
    _consentTimestamp =
        consentGranted ? (_consentTimestamp ?? DateTime.now()) : null;
    notifyListeners();
  }

  void updatePhotoSlot({
    required int index,
    required Uint8List imageBytes,
    String? filePath,
    required PhotoValidationResult validation,
  }) {
    if (index < 0 || index >= _slots.length) return;
    _slots[index] = CapturedPhotoSlot(
      index: index,
      poseInstruction: _slots[index].poseInstruction,
      imageBytes: imageBytes,
      filePath: filePath,
      validation: validation,
    );
    notifyListeners();
  }

  void clearPhotoSlot(int index) {
    if (index < 0 || index >= _slots.length) return;
    _slots[index] = CapturedPhotoSlot(
      index: index,
      poseInstruction: _slots[index].poseInstruction,
    );
    notifyListeners();
  }

  int nextPendingSlotIndex() {
    final idx = _slots.indexWhere((s) => !s.isValidated);
    return idx == -1 ? 0 : idx;
  }

  void reset() {
    _name = '';
    _usn = '';
    _email = '';
    _password = '';
    _consentGranted = false;
    _consentTimestamp = null;
    _slots = _createEmptySlots();
    notifyListeners();
  }
}
