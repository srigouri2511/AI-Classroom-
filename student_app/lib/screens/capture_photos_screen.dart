import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/student_model.dart';
import '../routes/router.dart';
import '../services/camera_service.dart';
import '../services/photo_validation_service.dart';
import '../services/registration_draft_provider.dart';
import '../services/temp_file_helper_stub.dart'
    if (dart.library.io) '../services/temp_file_helper_io.dart';
import '../utils/constants.dart';

class CapturePhotosScreen extends StatefulWidget {
  const CapturePhotosScreen({super.key});

  @override
  State<CapturePhotosScreen> createState() => _CapturePhotosScreenState();
}

class _CapturePhotosScreenState extends State<CapturePhotosScreen> {
  final CameraCaptureService _cameraService = CameraCaptureService();
  bool _isCameraInitializing = true;
  bool _isProcessingCapture = false;
  String? _cameraError;
  int _activeSlotIndex = 0;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    final draft = context.read<RegistrationDraftProvider>();
    if (!draft.consentGranted) {
      setState(() {
        _isCameraInitializing = false;
        _cameraError =
            'Camera access is blocked until explicit facial data consent is granted.';
      });
      return;
    }

    setState(() {
      _isCameraInitializing = true;
      _cameraError = null;
    });

    try {
      await _cameraService.initializeFrontCamera();
    } catch (err) {
      _cameraError = 'Unable to start live camera: $err';
    } finally {
      if (mounted) {
        setState(() => _isCameraInitializing = false);
      }
    }
  }

  @override
  void dispose() {
    _cameraService.dispose();
    super.dispose();
  }

  Future<void> _captureAndValidate() async {
    if (_isProcessingCapture || !_cameraService.isInitialized) return;

    setState(() => _isProcessingCapture = true);
    final draft = context.read<RegistrationDraftProvider>();
    final validator = context.read<PhotoValidationService>();

    try {
      final photo = await _cameraService.capturePhoto();
      final bytes = await photo.readAsBytes();
      final result = await validator.validateAndExtractEmbedding(
        imageBytes: bytes,
        filePath: photo.path,
      );
      // Original camera file is deleted immediately after embedding extraction
      await deleteFileIfExists(photo.path);

      if (!mounted) return;
      draft.updatePhotoSlot(
        index: _activeSlotIndex,
        imageBytes: bytes,
        validation: result,
      );

      if (result.isValid) {
        final nextIndex = draft.nextPendingSlotIndex();
        setState(() => _activeSlotIndex = nextIndex);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: kSuccessColor,
            content: Text(
              'Photo verified (${draft.validatedCount}/$kRequiredPhotoCount).',
            ),
            duration: const Duration(seconds: 1),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: kErrorColor,
            content: Text(
              result.rejectionReasons.isNotEmpty
                  ? result.rejectionReasons.first
                  : 'Photo rejected. Please retake.',
            ),
          ),
        );
      }
    } catch (err) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: kErrorColor,
          content: Text('Capture failed: $err'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isProcessingCapture = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final draft = context.watch<RegistrationDraftProvider>();
    final slots = draft.slots;
    final activeSlot = slots[_activeSlotIndex];
    final progress = draft.validatedCount / kRequiredPhotoCount;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Step 3 & 4: Photos (${draft.validatedCount}/$kRequiredPhotoCount)',
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 8,
                      backgroundColor: const Color(0xFFE2E8F0),
                      color: draft.isReadyToSubmit
                          ? kSuccessColor
                          : kPrimaryColor,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Photo ${_activeSlotIndex + 1} of $kRequiredPhotoCount: ${activeSlot.poseInstruction}',
                    style: kSubheadStyle.copyWith(fontSize: 15),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _buildCameraViewport(),
                      IgnorePointer(
                        child: Center(
                          child: Container(
                            width: 210,
                            height: 270,
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: activeSlot.isRejected
                                    ? kErrorColor
                                    : activeSlot.isValidated
                                        ? kSuccessColor
                                        : Colors.white,
                                width: 3,
                              ),
                              borderRadius: BorderRadius.circular(135),
                            ),
                          ),
                        ),
                      ),
                      if (_isProcessingCapture)
                        Container(
                          color: Colors.black45,
                          child: const Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                CircularProgressIndicator(color: Colors.white),
                                SizedBox(height: 12),
                                Text(
                                  'Validating quality & face visibility...',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            if (activeSlot.isRejected)
              Container(
                margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: kErrorColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: kErrorColor.withValues(alpha: 0.4)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded, color: kErrorColor),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        activeSlot.validation!.rejectionReasons.join(' '),
                        style: const TextStyle(
                          color: kErrorColor,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            SizedBox(
              height: 84,
              child: ListView.separated(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                scrollDirection: Axis.horizontal,
                itemCount: slots.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) =>
                    _buildThumbnailTile(slots[index], index == _activeSlotIndex),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Row(
                children: [
                  if (activeSlot.isCaptured)
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(50),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: _isProcessingCapture
                            ? null
                            : () => draft.clearPhotoSlot(_activeSlotIndex),
                        icon: const Icon(Icons.refresh),
                        label: const Text('Retake'),
                      ),
                    ),
                  if (activeSlot.isCaptured) const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: draft.validatedCount == kRequiredPhotoCount
                        ? ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: draft.allPhotosMatchEachOther
                                  ? kSuccessColor
                                  : kWarningColor,
                            ),
                            onPressed: () {
                              if (!draft.allPhotosMatchEachOther) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    backgroundColor: kErrorColor,
                                    content: Text(
                                      'Not all 10 photos match the same person. Retake inconsistent photos.',
                                    ),
                                  ),
                                );
                                return;
                              }
                              Navigator.pushNamed(
                                context,
                                Routes.reviewSubmit,
                              );
                            },
                            icon: const Icon(Icons.check_circle_outline),
                            label: const Text('Proceed to Duplicate Check'),
                          )
                        : ElevatedButton.icon(
                            onPressed: (_cameraService.isInitialized &&
                                    !_isProcessingCapture)
                                ? _captureAndValidate
                                : null,
                            icon: const Icon(Icons.camera_alt),
                            label: Text(
                              activeSlot.isCaptured
                                  ? 'Retake Photo #${_activeSlotIndex + 1}'
                                  : 'Capture Photo #${_activeSlotIndex + 1}',
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCameraViewport() {
    if (_isCameraInitializing) {
      return Container(
        color: Colors.black87,
        child: const Center(
          child: CircularProgressIndicator(color: Colors.white),
        ),
      );
    }
    if (_cameraError != null || !_cameraService.isInitialized) {
      return Container(
        color: const Color(0xFF0F172A),
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.videocam_off_outlined,
                color: Colors.white70, size: 48),
            const SizedBox(height: 12),
            Text(
              _cameraError ?? 'Camera unavailable.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white),
            ),
            const SizedBox(height: 16),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white54),
              ),
              onPressed: _initCamera,
              child: const Text('Retry Camera'),
            ),
          ],
        ),
      );
    }
    return CameraPreview(_cameraService.controller!);
  }

  Widget _buildThumbnailTile(CapturedPhotoSlot slot, bool isSelected) {
    Color borderColor = const Color(0xFFCBD5E1);
    if (slot.isValidated) borderColor = kSuccessColor;
    if (slot.isRejected) borderColor = kErrorColor;
    if (isSelected) borderColor = kPrimaryColor;

    return GestureDetector(
      onTap: () => setState(() => _activeSlotIndex = slot.index),
      child: Container(
        width: 58,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: borderColor, width: isSelected ? 2.5 : 1.5),
          color: Colors.white,
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (slot.imageBytes != null)
              Image.memory(slot.imageBytes!, fit: BoxFit.cover)
            else
              Center(
                child: Text(
                  '${slot.index + 1}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: kTextSecondary,
                  ),
                ),
              ),
            if (slot.isValidated || slot.isRejected)
              Positioned(
                right: 2,
                top: 2,
                child: CircleAvatar(
                  radius: 9,
                  backgroundColor:
                      slot.isValidated ? kSuccessColor : kErrorColor,
                  child: Icon(
                    slot.isValidated ? Icons.check : Icons.close,
                    size: 12,
                    color: Colors.white,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
