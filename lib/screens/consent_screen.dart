import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Version of the consent wording the student agreed to. Change it whenever
/// the text below changes, so stored consents can be matched to the wording.
const consentVersion = 'draft-2026-11';

/// Proof that the student agreed, kept by the caller.
///
/// TODO(contineo-api): send this to the backend with the audit log (WP4).
/// It must be stored before any face data is.
class ConsentRecord {
  const ConsentRecord({required this.version, required this.acceptedAt});

  final String version;
  final DateTime acceptedAt;
}

/// Asks for consent before any selfie is taken.
///
/// The briefing's privacy rules: consent is recorded in the app before any
/// selfie, and students who decline are marked manually instead.
///
/// The wording below follows the briefing (privacy slide, DPDP Act 2023) but
/// it is DRAFT text. Contineo / the institution must approve the final
/// wording before the pilot.
class ConsentScreen extends StatefulWidget {
  const ConsentScreen({
    super.key,
    required this.onAccepted,
    required this.onDeclined,
  });

  final ValueChanged<ConsentRecord> onAccepted;
  final VoidCallback onDeclined;

  @override
  State<ConsentScreen> createState() => _ConsentScreenState();
}

class _ConsentScreenState extends State<ConsentScreen> {
  bool _agreed = false;

  static const _points = <(IconData, String, String)>[
    (
      Icons.photo_camera_outlined,
      'What we ask for',
      '2 to 3 selfies, taken now with this phone\'s camera.',
    ),
    (
      Icons.storage_outlined,
      'What is kept',
      'Only a numeric face profile. Your selfies are deleted after enrolment.',
    ),
    (
      Icons.how_to_reg_outlined,
      'What it is used for',
      'Only to mark your attendance at your institution. Nothing else.',
    ),
    (
      Icons.lock_outline,
      'How it is protected',
      'Encrypted when sent and when stored, and processed only on servers in '
          'India.',
    ),
    (
      Icons.delete_outline,
      'Your right to erase',
      'Your face data can be deleted at any time from the admin screen.',
    ),
    (
      Icons.person_outline,
      'You can say no',
      'If you decline, no selfie is taken and your faculty will mark your '
          'attendance manually.',
    ),
  ];

  void _accept() {
    widget.onAccepted(
      ConsentRecord(version: consentVersion, acceptedAt: DateTime.now()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Face enrolment'),
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.maroon,
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                    children: [
                      Text(
                        'Your consent',
                        style: textTheme.headlineSmall?.copyWith(
                          color: AppColors.maroon,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'To mark your attendance from class photos, the app '
                        'needs to recognise your face. Please read how your '
                        'face data is handled.',
                        style: textTheme.bodyMedium
                            ?.copyWith(color: AppColors.textMuted),
                      ),
                      const SizedBox(height: 20),
                      for (final (icon, title, text) in _points)
                        _ConsentPoint(icon: icon, title: title, text: text),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: _agreed,
                        onChanged: (v) => setState(() => _agreed = v ?? false),
                        title: const Text(
                          'I have read the above and agree to my face data '
                          'being used for attendance.',
                        ),
                      ),
                      const SizedBox(height: 8),
                      FilledButton(
                        onPressed: _agreed ? _accept : null,
                        child: const Text('I agree and continue'),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: widget.onDeclined,
                        child: const Text('I do not agree'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ConsentPoint extends StatelessWidget {
  const _ConsentPoint({
    required this.icon,
    required this.title,
    required this.text,
  });

  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AppColors.red),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: textTheme.titleSmall?.copyWith(
                    color: AppColors.maroon,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(text, style: textTheme.bodyMedium),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
