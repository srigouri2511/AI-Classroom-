import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/faculty_models.dart';
import '../services/faculty_api_service.dart';
import '../utils/constants.dart';

class AttendanceReviewScreen extends StatefulWidget {
  final Classroom classroom;
  final int photoCount;
  final int totalFacesDetected;
  final FaceMatchPreviewResult matchPreview;

  const AttendanceReviewScreen({
    super.key,
    required this.classroom,
    required this.photoCount,
    required this.totalFacesDetected,
    required this.matchPreview,
  });

  @override
  State<AttendanceReviewScreen> createState() => _AttendanceReviewScreenState();
}

class _AttendanceReviewScreenState extends State<AttendanceReviewScreen> {
  late List<AttendancePreviewRow> _rows;
  bool _isSaving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _rows = List<AttendancePreviewRow>.from(widget.matchPreview.previewRows);
  }

  void _toggleStatus(int index) {
    final current = _rows[index];
    final nextPresent = !current.isPresent;
    setState(() {
      _rows[index] = AttendancePreviewRow(
        studentId: current.studentId,
        name: current.name,
        usn: current.usn,
        matchPercentage: current.matchPercentage,
        attendanceStatus: nextPresent ? 'Present' : 'Absent',
      );
    });
  }

  Future<void> _saveAttendance() async {
    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      await context.read<FacultyApiService>().generateAttendanceFromMatches(
            classId: widget.classroom.classId,
            previewRows: _rows,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: kSuccessColor,
          content: Text('Attendance saved to shared database.'),
        ),
      );
      Navigator.pop(context, true);
    } on FacultyApiException catch (err) {
      setState(() => _error = err.message);
    } catch (_) {
      setState(() => _error = 'Failed to save attendance.');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final presentCount = _rows.where((r) => r.isPresent).length;
    final absentCount = _rows.length - presentCount;

    return Scaffold(
      appBar: AppBar(
        title: Text('Step 6 & 7: Review • ${widget.classroom.classCode}'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              children: [
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.all(16),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Photos Analyzed: ${widget.photoCount} • Faces Detected: ${widget.totalFacesDetected}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          _statBadge('Present: $presentCount', kSuccessColor),
                          _statBadge('Absent: $absentCount', kErrorColor),
                          if (widget.matchPreview.duplicateDetectionCount > 0)
                            _statBadge(
                              'Cross-photo duplicates avoided: ${widget.matchPreview.duplicateDetectionCount}',
                              kPrimaryColor,
                            ),
                          if (widget.matchPreview.unmatchedProbeCount > 0)
                            _statBadge(
                              'Uncertain/Unmatched faces: ${widget.matchPreview.unmatchedProbeCount}',
                              kWarningColor,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (_error != null)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: kErrorColor.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                      border:
                          Border.all(color: kErrorColor.withValues(alpha: 0.35)),
                    ),
                    child: Text(
                      _error!,
                      style: const TextStyle(
                        color: kErrorColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Card(
                      elevation: 0,
                      color: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: const BorderSide(color: Color(0xFFE2E8F0)),
                      ),
                      child: SingleChildScrollView(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: DataTable(
                            columnSpacing: 16,
                            horizontalMargin: 12,
                            columns: const [
                              DataColumn(label: Text('Student Name')),
                              DataColumn(label: Text('USN')),
                              DataColumn(label: Text('Match %')),
                              DataColumn(label: Text('Status')),
                              DataColumn(label: Text('Review')),
                            ],
                            rows: List<DataRow>.generate(_rows.length, (index) {
                              final row = _rows[index];
                              return DataRow(
                                cells: [
                                  DataCell(Text(
                                    row.name,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600),
                                  )),
                                  DataCell(Text(row.usn)),
                                  DataCell(Text(
                                      '${row.matchPercentage.toStringAsFixed(1)}%')),
                                  DataCell(
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: (row.isPresent
                                                ? kSuccessColor
                                                : kErrorColor)
                                            .withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            row.isPresent
                                                ? Icons.check_circle
                                                : Icons.cancel,
                                            size: 16,
                                            color: row.isPresent
                                                ? kSuccessColor
                                                : kErrorColor,
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            row.attendanceStatus,
                                            style: TextStyle(
                                              color: row.isPresent
                                                  ? kSuccessColor
                                                  : kErrorColor,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  DataCell(
                                    Switch(
                                      value: row.isPresent,
                                      activeThumbColor: kSuccessColor,
                                      onChanged: _isSaving
                                          ? null
                                          : (_) => _toggleStatus(index),
                                    ),
                                  ),
                                ],
                              );
                            }),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: _isSaving
                              ? null
                              : () => Navigator.pop(context, false),
                          child: const Text('Re-upload Photos'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: ElevatedButton.icon(
                          onPressed: _isSaving ? null : _saveAttendance,
                          icon: _isSaving
                              ? const SizedBox(
                                  height: 18,
                                  width: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.save_outlined),
                          label: Text(
                              _isSaving ? 'Saving...' : 'Save Attendance'),
                        ),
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

  Widget _statBadge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: 12.5,
        ),
      ),
    );
  }
}
