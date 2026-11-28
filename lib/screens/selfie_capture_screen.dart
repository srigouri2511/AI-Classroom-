import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../services/camera_service.dart';
import '../services/selfie_quality.dart';
import '../theme/app_theme.dart';
import '../widgets/message_banner.dart';

enum _CameraStatus { starting, ready, permissionDenied, noCamera, unavailable }

/// Guided selfie capture for enrolment: 2 to 3 selfies, each checked for
/// quality on the phone before it is accepted.
///
/// Privacy (briefing, "Embeddings, not photos"):
///  * the selfies live only in memory; nothing is written to storage, and the
///    camera's temporary file is deleted as soon as it is read;
///  * leaving the screen discards them;
///  * [onCompleted] hands them to the caller, which must send them to the
///    recognition engine and then drop them. That part (WP3/WP4) is not built
///    yet.
class SelfieCaptureScreen extends StatefulWidget {
  const SelfieCaptureScreen({
    super.key,
    required this.camera,
    required this.qualityChecker,
    required this.onCompleted,
  });

  static const minPhotos = 2;
  static const maxPhotos = 3;

  /// Owned by this screen: it is disposed together with the screen.
  final SelfieCamera camera;
  final SelfieQualityChecker qualityChecker;
  final ValueChanged<List<Uint8List>> onCompleted;

  @override
  State<SelfieCaptureScreen> createState() => _SelfieCaptureScreenState();
}

class _SelfieCaptureScreenState extends State<SelfieCaptureScreen>
    with WidgetsBindingObserver {
  static const _instructions = <(String, String)>[
    ('Look straight at the camera', 'Keep your face inside the oval.'),
    ('Turn your head a little to the left', 'Keep your face inside the oval.'),
    ('Turn your head a little to the right', 'Keep your face inside the oval.'),
  ];

  _CameraStatus _status = _CameraStatus.starting;
  final List<Uint8List> _photos = [];
  bool _busy = false; // taking or checking a photo
  bool _suspended = false; // camera released because the app left the screen
  String? _feedback;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.camera.dispose();
    _photos.clear(); // selfies are not kept once the screen is gone
    super.dispose();
  }

  /// Give the camera back while the app is in the background, and take it
  /// again when the student returns.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      // Ignore this while starting: the system permission dialog also makes
      // the app "inactive" and must not tear down the start-up.
      if (_status == _CameraStatus.ready) {
        _suspended = true;
        setState(() => _status = _CameraStatus.starting);
        widget.camera.release();
      }
    } else if (state == AppLifecycleState.resumed && _suspended) {
      _suspended = false;
      _startCamera();
    }
  }

  Future<void> _startCamera() async {
    try {
      await widget.camera.initialize();
      if (!mounted) return;
      setState(() => _status = _CameraStatus.ready);
    } on CameraFailureException catch (e) {
      if (!mounted || e.failure == CameraFailure.cancelled) return;
      setState(() {
        switch (e.failure) {
          case CameraFailure.permissionDenied:
            _status = _CameraStatus.permissionDenied;
          case CameraFailure.noCamera:
            _status = _CameraStatus.noCamera;
          case CameraFailure.unavailable:
          case CameraFailure.cancelled:
            _status = _CameraStatus.unavailable;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _status = _CameraStatus.unavailable);
    }
  }

  void _retryCamera() {
    setState(() => _status = _CameraStatus.starting);
    _startCamera();
  }

  Future<void> _takeSelfie() async {
    if (_busy || _photos.length >= SelfieCaptureScreen.maxPhotos) return;
    setState(() {
      _busy = true;
      _feedback = null;
    });

    Uint8List? accepted;
    String? feedback;
    try {
      final bytes = await widget.camera.capture();
      final result = await widget.qualityChecker.check(bytes);
      if (result.isGood) {
        accepted = bytes;
      } else {
        feedback = result.message;
      }
    } catch (_) {
      feedback = 'Could not take the photo. Please try again.';
    }

    if (!mounted) return;
    setState(() {
      _busy = false;
      _feedback = feedback;
      if (accepted != null) _photos.add(accepted);
    });
  }

  void _removePhoto(int index) {
    setState(() {
      _photos.removeAt(index);
      _feedback = null;
    });
  }

  void _finish() {
    if (_photos.length < SelfieCaptureScreen.minPhotos) return;
    // Hand over a copy: this screen clears its own list when it closes.
    widget.onCompleted(List<Uint8List>.of(_photos));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Take your selfies'),
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.maroon,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: switch (_status) {
              _CameraStatus.starting => const _CenteredMessage(
                  loading: true,
                  text: 'Starting the camera…',
                ),
              _CameraStatus.permissionDenied => _CenteredMessage(
                  icon: Icons.no_photography_outlined,
                  text: 'Camera access is needed to take your selfies. '
                      'Tap "Try again" and choose Allow.\n\n'
                      'If you blocked it earlier, open your phone Settings, '
                      'go to Apps, then Contineo Attendance, then Permissions, '
                      'and allow Camera.',
                  onRetry: _retryCamera,
                ),
              _CameraStatus.noCamera => const _CenteredMessage(
                  icon: Icons.no_photography_outlined,
                  text: 'This phone has no camera, so it cannot be used for '
                      'enrolment.',
                ),
              _CameraStatus.unavailable => _CenteredMessage(
                  icon: Icons.error_outline,
                  text: 'The camera could not be started. Close other apps '
                      'that may be using it and try again.',
                  onRetry: _retryCamera,
                ),
              _CameraStatus.ready => _buildCapture(context),
            },
          ),
        ),
      ),
    );
  }

  Widget _buildCapture(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final count = _photos.length;
    final isFull = count >= SelfieCaptureScreen.maxPhotos;
    final canFinish = count >= SelfieCaptureScreen.minPhotos;
    // Guidance for the next selfie to take (the last one is reused if needed).
    final instruction =
        _instructions[count < _instructions.length ? count : _instructions.length - 1];

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            isFull
                ? 'All $count selfies taken'
                : 'Selfie ${count + 1} of ${SelfieCaptureScreen.maxPhotos}',
            style: textTheme.labelLarge?.copyWith(
              color: AppColors.red,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            isFull ? 'You can finish now.' : instruction.$1,
            style: textTheme.titleMedium?.copyWith(
              color: AppColors.maroon,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (!isFull) ...[
            const SizedBox(height: 2),
            Text(
              '${instruction.$2} Make sure there is good light on your face.',
              style: textTheme.bodyMedium?.copyWith(color: AppColors.textMuted),
            ),
          ],
          const SizedBox(height: 12),
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: 3 / 4,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      const ColoredBox(color: Colors.black),
                      widget.camera.buildPreview(context),
                      const CustomPaint(painter: _OvalGuidePainter()),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (_feedback != null) ...[
            MessageBanner(message: _feedback!),
            const SizedBox(height: 12),
          ],
          _Thumbnails(photos: _photos, onRemove: _removePhoto),
          const SizedBox(height: 12),
          if (!isFull)
            // Plain FilledButton (not FilledButton.icon) so tests can find it
            // by type.
            FilledButton(
              onPressed: _busy ? null : _takeSelfie,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.photo_camera, size: 20),
                  const SizedBox(width: 10),
                  Text(_busy ? 'Checking…' : 'Take selfie'),
                ],
              ),
            ),
          if (canFinish) ...[
            const SizedBox(height: 8),
            isFull
                ? FilledButton(
                    onPressed: _busy ? null : _finish,
                    child: const Text('Done'),
                  )
                : OutlinedButton(
                    onPressed: _busy ? null : _finish,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    child: const Text('Done'),
                  ),
          ],
        ],
      ),
    );
  }
}

/// Small previews of the accepted selfies, each with a remove button.
class _Thumbnails extends StatelessWidget {
  const _Thumbnails({required this.photos, required this.onRemove});

  final List<Uint8List> photos;
  final ValueChanged<int> onRemove;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 64,
      child: Row(
        children: [
          for (var i = 0; i < SelfieCaptureScreen.maxPhotos; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            SizedBox(
              width: 64,
              height: 64,
              child: i < photos.length
                  ? Stack(
                      fit: StackFit.expand,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: Image.memory(
                            photos[i],
                            fit: BoxFit.cover,
                            gaplessPlayback: true,
                            errorBuilder: (_, __, ___) =>
                                const ColoredBox(color: AppColors.border),
                          ),
                        ),
                        Align(
                          alignment: Alignment.topRight,
                          child: Material(
                            color: Colors.black54,
                            shape: const CircleBorder(),
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: () => onRemove(i),
                              child: Tooltip(
                                message: 'Remove selfie ${i + 1}',
                                child: const Padding(
                                  padding: EdgeInsets.all(3),
                                  child: Icon(Icons.close,
                                      size: 14, color: Colors.white),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    )
                  : DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border.all(color: AppColors.border),
                        borderRadius: BorderRadius.circular(6),
                        color: Colors.white,
                      ),
                      child: Center(
                        child: Text(
                          '${i + 1}',
                          style: const TextStyle(color: AppColors.textMuted),
                        ),
                      ),
                    ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Dims everything outside an oval so the student centres their face in it.
class _OvalGuidePainter extends CustomPainter {
  const _OvalGuidePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final oval = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: size.width * 0.7,
      height: size.height * 0.7,
    );
    final dimmed = Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & size),
      Path()..addOval(oval),
    );
    canvas.drawPath(dimmed, Paint()..color = const Color(0x99000000));
    canvas.drawOval(
      oval,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _CenteredMessage extends StatelessWidget {
  const _CenteredMessage({
    required this.text,
    this.icon,
    this.loading = false,
    this.onRetry,
  });

  final String text;
  final IconData? icon;
  final bool loading;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (loading)
            const CircularProgressIndicator()
          else if (icon != null)
            Icon(icon, size: 48, color: AppColors.red),
          const SizedBox(height: 16),
          Text(text, textAlign: TextAlign.center),
          if (onRetry != null) ...[
            const SizedBox(height: 24),
            FilledButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ],
      ),
    );
  }
}
