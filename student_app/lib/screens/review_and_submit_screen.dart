import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/student_model.dart';
import '../routes/router.dart';
import '../services/registration_draft_provider.dart';
import '../services/student_api_service.dart';
import '../utils/constants.dart';

class ReviewAndSubmitScreen extends StatefulWidget {
  const ReviewAndSubmitScreen({super.key});

  @override
  State<ReviewAndSubmitScreen> createState() => _ReviewAndSubmitScreenState();
}

class _ReviewAndSubmitScreenState extends State<ReviewAndSubmitScreen> {
  bool _isSubmitting = false;
  DuplicateCheckResult? _duplicateResult;
  String? _statusMessage;
  String? _errorMessage;

  Future<void> _runDuplicateCheckAndSave() async {
    final draft = context.read<RegistrationDraftProvider>();
    if (!draft.isReadyToSubmit) {
      setState(() {
        _errorMessage =
            'Please complete student details, consent, and all $kRequiredPhotoCount validated photos.';
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
      _duplicateResult = null;
      _statusMessage = 'Step 5: Checking for duplicate USN and face records...';
    });

    final api = context.read<StudentApiService>();
    final faceVectors = draft.collectedFaceVectors;

    try {
      final duplicateCheck = await api.checkDuplicate(
        usn: draft.usn,
        email: draft.email,
        faceVectors: faceVectors,
      );

      if (!mounted) return;
      setState(() => _duplicateResult = duplicateCheck);

      if (duplicateCheck.isDuplicate) {
        setState(() {
          _isSubmitting = false;
          _statusMessage = null;
          _errorMessage =
              'Duplicate registration rejected:\n${duplicateCheck.reasons.join('\n')}';
        });
        return;
      }

      setState(() {
        _statusMessage =
            'Step 6: Saving student profile and encrypted face vectors...';
      });

      await api.registerStudent(
        StudentRegistrationRequest(
          name: draft.name,
          usn: draft.usn,
          email: draft.email,
          password: draft.password,
          consentGranted: draft.consentGranted,
          consentTimestamp: draft.consentTimestamp ?? DateTime.now(),
          faceVectors: faceVectors,
        ),
      );

      if (!mounted) return;
      draft.reset();
      Navigator.pushNamedAndRemoveUntil(
        context,
        Routes.profile,
        (route) => false,
      );
    } on StudentApiException catch (err) {
      if (!mounted) return;
      setState(() {
        _statusMessage = null;
        _errorMessage = err.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _statusMessage = null;
        _errorMessage = 'Failed to save student record to shared backend.';
      });
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final draft = context.watch<RegistrationDraftProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('Step 5 & 6: Verify & Save')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Card(
                    elevation: 0,
                    color: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Registration Summary',
                              style: kSubheadStyle),
                          const Divider(height: 24),
                          _infoRow('Student Name', draft.name),
                          _infoRow('USN', draft.usn),
                          _infoRow('Email', draft.email),
                          _infoRow(
                            'Validated Photos',
                            '${draft.validatedCount} / $kRequiredPhotoCount',
                          ),
                          _infoRow(
                            'Face Embeddings Ready',
                            '${draft.collectedFaceVectors.length} vectors',
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_duplicateResult != null && !_duplicateResult!.isDuplicate)
                    Container(
                      margin: const EdgeInsets.only(top: 16),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: kSuccessColor.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: kSuccessColor.withValues(alpha: 0.35),
                        ),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.verified, color: kSuccessColor),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'No duplicate USN, email, or face record found.',
                              style: TextStyle(
                                color: kSuccessColor,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (_statusMessage != null) ...[
                    const SizedBox(height: 16),
                    Card(
                      elevation: 0,
                      color: kPrimaryColor.withValues(alpha: 0.06),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(
                          color: kPrimaryColor.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const LinearProgressIndicator(minHeight: 5),
                            const SizedBox(height: 10),
                            Text(
                              _statusMessage!,
                              style: const TextStyle(
                                color: kPrimaryColor,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  if (_errorMessage != null) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: kErrorColor.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: kErrorColor.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _errorMessage!,
                            style: const TextStyle(
                              color: kErrorColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (_duplicateResult?.isDuplicate == true) ...[
                            const SizedBox(height: 10),
                            TextButton(
                              onPressed: () {
                                Navigator.pushNamedAndRemoveUntil(
                                  context,
                                  Routes.login,
                                  (route) => false,
                                );
                              },
                              child: const Text('Go to Existing Student Login'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  ElevatedButton.icon(
                    onPressed:
                        _isSubmitting ? null : _runDuplicateCheckAndSave,
                    icon: const Icon(Icons.cloud_upload_outlined),
                    label: Text(
                      _isSubmitting
                          ? 'Processing...'
                          : 'Run Duplicate Check & Save Student',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 150,
            child: Text(
              label,
              style: const TextStyle(
                color: kTextSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                color: kTextPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
