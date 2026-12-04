import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../routes/router.dart';
import '../services/consent_service.dart';
import '../services/registration_draft_provider.dart';
import '../utils/constants.dart';
import '../utils/validators.dart';

class StudentRegistrationScreen extends StatefulWidget {
  const StudentRegistrationScreen({super.key});

  @override
  State<StudentRegistrationScreen> createState() =>
      _StudentRegistrationScreenState();
}

class _StudentRegistrationScreenState extends State<StudentRegistrationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _usnController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _consentChecked = false;
  bool _isProceeding = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final draft = context.read<RegistrationDraftProvider>();
    _nameController.text = draft.name;
    _usnController.text = draft.usn;
    _emailController.text = draft.email;
    _passwordController.text = draft.password;
    _consentChecked = draft.consentGranted;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _usnController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _proceedToCamera() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_consentChecked) {
      setState(() {
        _errorMessage =
            'Explicit facial data consent is required before accessing the camera.';
      });
      return;
    }

    setState(() {
      _isProceeding = true;
      _errorMessage = null;
    });

    final name = _nameController.text.trim();
    final usn = _usnController.text.trim().toUpperCase();
    final email = _emailController.text.trim().toLowerCase();
    final password = _passwordController.text;

    try {
      await context.read<ConsentService>().giveConsent();
      if (!mounted) return;

      context.read<RegistrationDraftProvider>().setStudentDetails(
            name: name,
            usn: usn,
            email: email,
            password: password,
            consentGranted: true,
          );

      Navigator.pushNamed(context, Routes.capturePhotos);
    } finally {
      if (mounted) {
        setState(() => _isProceeding = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Step 2: Student Registration')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Enter Your Institutional Details',
                      style: kHeadlineStyle,
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Next, you will capture 10 live photos for facial recognition attendance.',
                      style: kBodyStyle,
                    ),
                    const SizedBox(height: 20),
                    TextFormField(
                      controller: _nameController,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Full Name',
                        hintText: 'Aarav Sharma',
                        prefixIcon: Icon(Icons.person_outline),
                      ),
                      validator: Validators.validateName,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _usnController,
                      textCapitalization: TextCapitalization.characters,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'University Seat Number (USN)',
                        hintText: '1CR21CS001',
                        prefixIcon: Icon(Icons.badge_outlined),
                      ),
                      validator: Validators.validateUsn,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Institutional Email',
                        hintText: 'aarav.sharma@contineo.edu',
                        prefixIcon: Icon(Icons.email_outlined),
                      ),
                      validator: Validators.validateEmail,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      textInputAction: TextInputAction.done,
                      decoration: InputDecoration(
                        labelText: 'Password',
                        hintText: 'Minimum 6 characters',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility
                                : Icons.visibility_off,
                          ),
                          onPressed: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                        ),
                      ),
                      validator: Validators.validatePassword,
                    ),
                    const SizedBox(height: 20),
                    Card(
                      elevation: 0,
                      color: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: const BorderSide(color: Color(0xFFE2E8F0)),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Facial Biometric Consent (DPDP Act, 2023)',
                              style: kSubheadStyle,
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              '10 live photos will be validated on-device (no glasses, no mask, plain background, liveness check) to generate encrypted facial vectors linked to your USN. Original photos are deleted after embedding.',
                              style: kBodyStyle,
                            ),
                            const SizedBox(height: 8),
                            CheckboxListTile(
                              contentPadding: EdgeInsets.zero,
                              value: _consentChecked,
                              controlAffinity: ListTileControlAffinity.leading,
                              title: const Text(
                                'I explicitly consent to facial vector enrolment for classroom attendance.',
                                style: TextStyle(fontSize: 13.5),
                              ),
                              onChanged: (val) {
                                setState(() {
                                  _consentChecked = val ?? false;
                                  if (_consentChecked) _errorMessage = null;
                                });
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (_errorMessage != null) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: kErrorColor.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: kErrorColor.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Text(
                          _errorMessage!,
                          style: const TextStyle(
                            color: kErrorColor,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    ElevatedButton.icon(
                      onPressed: _isProceeding ? null : _proceedToCamera,
                      icon: const Icon(Icons.camera_alt_outlined),
                      label: const Text('Continue to 10-Photo Capture'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
