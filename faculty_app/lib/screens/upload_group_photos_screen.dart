import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../models/faculty_models.dart';
import '../services/classroom_face_service.dart';
import '../services/faculty_api_service.dart';
import '../utils/constants.dart';
import 'attendance_review_screen.dart';

class UploadGroupPhotosScreen extends StatefulWidget {
  final Classroom classroom;

  const UploadGroupPhotosScreen({super.key, required this.classroom});

  @override
  State<UploadGroupPhotosScreen> createState() =>
      _UploadGroupPhotosScreenState();
}

class _UploadGroupPhotosScreenState extends State<UploadGroupPhotosScreen> {
  final ImagePicker _picker = ImagePicker();
  final List<UploadedGroupPhoto> _photos = [];
  bool _isProcessing = false;
  String? _error;

  Future<void> _pickMultipleFromGallery() async {
    final files = await _picker.pickMultiImage(imageQuality: 90);
    if (files.isEmpty) return;

    final loaded = <UploadedGroupPhoto>[];
    for (final file in files) {
      final bytes = await file.readAsBytes();
      loaded.add(
        UploadedGroupPhoto(
          id: '${DateTime.now().microsecondsSinceEpoch}-${file.name}',
          fileName: file.name,
          filePath: file.path,
          bytes: bytes,
        ),
      );
    }

    if (!mounted) return;
    setState(() {
      _photos.addAll(loaded);
      _error = null;
    });
  }

  Future<void> _captureFromCamera() async {
    final file = await _picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 90,
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    setState(() {
      _photos.add(
        UploadedGroupPhoto(
          id: '${DateTime.now().microsecondsSinceEpoch}-${file.name}',
          fileName: file.name,
          filePath: file.path,
          bytes: bytes,
        ),
      );
      _error = null;
    });
  }

  Future<void> _replacePhoto(int index) async {
    final file = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 90,
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    setState(() {
      _photos[index] = _photos[index].copyWith(
        fileName: file.name,
        filePath: file.path,
        bytes: bytes,
      );
      _error = null;
    });
  }

  void _removePhoto(int index) {
    setState(() {
      _photos.removeAt(index);
      _error = null;
    });
  }

  Future<void> _matchFacesAndContinue() async {
    if (_photos.isEmpty) {
      setState(() {
        _error = 'Upload at least one classroom photograph first.';
      });
      return;
    }

    setState(() {
      _isProcessing = true;
      _error = null;
    });

    final faceService = context.read<ClassroomFaceService>();
    final api = context.read<FacultyApiService>();

    try {
      final extraction = await faceService.extractClassroomProbeVectors(_photos);
      if (!mounted) return;

      setState(() {
        _photos
          ..clear()
          ..addAll(extraction.updatedPhotos);
      });

      if (extraction.probeVectors.isEmpty) {
        setState(() {
          _error =
              'No faces detected across the uploaded photographs. Replace or upload clearer classroom photos.';
        });
        return;
      }

      final matchPreview = await api.matchClassroomFaces(
        classId: widget.classroom.classId,
        probeVectors: extraction.probeVectors,
      );

      if (!mounted) return;
      final saved = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => AttendanceReviewScreen(
            classroom: widget.classroom,
            totalFacesDetected: extraction.totalFacesDetected,
            photoCount: _photos.length,
            matchPreview: matchPreview,
          ),
        ),
      );

      if (saved == true && mounted) {
        Navigator.pop(context, true);
      }
    } on FacultyApiException catch (err) {
      setState(() => _error = err.message);
    } catch (err) {
      setState(() => _error = 'Face matching failed: $err');
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Step 4: Group Photos • ${widget.classroom.classCode}'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed:
                          _isProcessing ? null : _pickMultipleFromGallery,
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text('Select Photos'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _isProcessing ? null : _captureFromCamera,
                      icon: const Icon(Icons.camera_alt_outlined),
                      label: const Text('Camera'),
                    ),
                  ),
                ],
              ),
            ),
            if (_isProcessing)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const LinearProgressIndicator(minHeight: 6),
                    const SizedBox(height: 6),
                    Text(
                      'Detecting faces & matching ${_photos.length} classroom photo(s)...',
                      style: const TextStyle(
                        color: kPrimaryColor,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            if (_error != null)
              Container(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: kErrorColor.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: kErrorColor.withValues(alpha: 0.35)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline, color: kErrorColor),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _error!,
                        style: const TextStyle(color: kErrorColor),
                      ),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: _photos.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Upload one or more classroom photographs.\nYou can preview, replace, or remove photos before matching faces.',
                          textAlign: TextAlign.center,
                          style: kBodyStyle,
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: _photos.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final photo = _photos[index];
                        return Card(
                          elevation: 0,
                          color: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: const BorderSide(color: Color(0xFFE2E8F0)),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              SizedBox(
                                height: 190,
                                child: Image.memory(
                                  photo.bytes,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 8),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            photo.fileName,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          if (photo.detectedFaceCount != null)
                                            Text(
                                              'Faces detected: ${photo.detectedFaceCount}',
                                              style: kBodyStyle.copyWith(
                                                fontSize: 12.5,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: _isProcessing
                                          ? null
                                          : () => _replacePhoto(index),
                                      child: const Text('Replace'),
                                    ),
                                    IconButton(
                                      tooltip: 'Remove photo',
                                      onPressed: _isProcessing
                                          ? null
                                          : () => _removePhoto(index),
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        color: kErrorColor,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: ElevatedButton.icon(
                onPressed: (_photos.isEmpty || _isProcessing)
                    ? null
                    : _matchFacesAndContinue,
                icon: _isProcessing
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.face_retouching_natural),
                label: Text(
                  _isProcessing
                      ? 'Matching Classroom Faces...'
                      : 'Match Faces (${_photos.length} Photos)',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
