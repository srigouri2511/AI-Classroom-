import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// A red message box, announced by screen readers when it appears.
class MessageBanner extends StatelessWidget {
  const MessageBanner({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.errorBackground,
          border: Border.all(color: AppColors.error),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.error_outline, color: AppColors.error, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(color: AppColors.error, height: 1.3),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
