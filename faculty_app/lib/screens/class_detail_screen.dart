import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/faculty_models.dart';
import '../services/faculty_api_service.dart';
import '../utils/constants.dart';
import 'upload_group_photos_screen.dart';

class ClassDetailScreen extends StatefulWidget {
  final String classId;

  const ClassDetailScreen({super.key, required this.classId});

  @override
  State<ClassDetailScreen> createState() => _ClassDetailScreenState();
}

class _ClassDetailScreenState extends State<ClassDetailScreen> {
  late Future<Classroom> _classFuture;
  late Future<List<AttendanceRecord>> _attendanceFuture;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    final api = context.read<FacultyApiService>();
    setState(() {
      _classFuture = api.fetchClassById(widget.classId);
      _attendanceFuture = api.fetchClassAttendance(widget.classId);
    });
  }

  Future<void> _openAddStudentsDialog(Classroom cls) async {
    final api = context.read<FacultyApiService>();
    final allStudents = await api.fetchRegisteredStudents();
    if (!mounted) return;

    final existingIds = cls.studentList.map((s) => s.studentId).toSet();
    final available =
        allStudents.where((s) => !existingIds.contains(s.studentId)).toList();

    if (available.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('All WP1 registered students are already enrolled.'),
        ),
      );
      return;
    }

    final selected = <String>{};
    final added = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Add Registered Students'),
          content: SizedBox(
            width: 400,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: available.length,
              itemBuilder: (_, idx) {
                final s = available[idx];
                return CheckboxListTile(
                  value: selected.contains(s.studentId),
                  title: Text(s.name),
                  subtitle: Text(s.usn),
                  onChanged: (val) {
                    setDialogState(() {
                      if (val == true) {
                        selected.add(s.studentId);
                      } else {
                        selected.remove(s.studentId);
                      }
                    });
                  },
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: selected.isEmpty
                  ? null
                  : () async {
                      await api.addStudentsToClass(
                        classId: cls.classId,
                        studentIds: selected.toList(),
                      );
                      if (context.mounted) Navigator.pop(context, true);
                    },
              style: ElevatedButton.styleFrom(minimumSize: const Size(110, 42)),
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );

    if (added == true && mounted) {
      _reload();
    }
  }

  String _formatDate(String iso) {
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return iso;
    return DateFormat.yMMMd().add_jm().format(dt);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Classroom>(
      future: _classFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError) {
          return Scaffold(
            appBar: AppBar(title: const Text('Class Details')),
            body: Center(child: Text('Error: ${snapshot.error}')),
          );
        }

        final cls = snapshot.data!;

        return DefaultTabController(
          length: 2,
          child: Scaffold(
            appBar: AppBar(
              title: Text('${cls.classCode} • ${cls.className}'),
              actions: [
                IconButton(
                  tooltip: 'Refresh',
                  icon: const Icon(Icons.refresh),
                  onPressed: _reload,
                ),
              ],
              bottom: const TabBar(
                tabs: [
                  Tab(text: 'Students Roster'),
                  Tab(text: 'Saved Attendance'),
                ],
              ),
            ),
            bottomNavigationBar: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: ElevatedButton.icon(
                  onPressed: cls.studentList.isEmpty
                      ? null
                      : () async {
                          final saved = await Navigator.push<bool>(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  UploadGroupPhotosScreen(classroom: cls),
                            ),
                          );
                          if (saved == true && mounted) {
                            _reload();
                          }
                        },
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('Take Attendance (Upload Group Photos)'),
                ),
              ),
            ),
            body: TabBarView(
              children: [
                _buildRosterTab(cls),
                _buildAttendanceTab(),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildRosterTab(Classroom cls) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          elevation: 0,
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: Color(0xFFE2E8F0)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Class Details', style: kSubheadStyle),
                const SizedBox(height: 8),
                Text('Code: ${cls.classCode}', style: kBodyStyle),
                Text('Name: ${cls.className}', style: kBodyStyle),
                if (cls.semester != null)
                  Text('Semester: ${cls.semester}', style: kBodyStyle),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Enrolled Students (${cls.studentList.length})',
              style: kSubheadStyle,
            ),
            TextButton.icon(
              onPressed: () => _openAddStudentsDialog(cls),
              icon: const Icon(Icons.person_add_alt_1_outlined),
              label: const Text('Enroll Students'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (cls.studentList.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(18),
              child: Text(
                'No students enrolled in this class yet. Enroll WP1 registered students above.',
                style: kBodyStyle,
              ),
            ),
          )
        else
          ...cls.studentList.map(
            (student) => Card(
              elevation: 0,
              color: Colors.white,
              margin: const EdgeInsets.only(bottom: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: kPrimaryColor.withValues(alpha: 0.1),
                  child: Text(
                    student.name.isNotEmpty
                        ? student.name[0].toUpperCase()
                        : 'S',
                    style: const TextStyle(
                      color: kPrimaryColor,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                title: Text(
                  student.name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text('${student.usn} • ${student.email}'),
                trailing: const Icon(Icons.face_retouching_natural,
                    color: kSuccessColor),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildAttendanceTab() {
    return FutureBuilder<List<AttendanceRecord>>(
      future: _attendanceFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('Error: ${snapshot.error}'));
        }
        final records = snapshot.data ?? const [];
        if (records.isEmpty) {
          return const Center(
            child: Text(
              'No attendance records saved for this class yet.',
              style: kBodyStyle,
            ),
          );
        }

        final presentTotal = records.where((r) => r.isPresent).length;
        final absentTotal = records.length - presentTotal;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                Expanded(
                  child: _historyStat(
                      'Present', '$presentTotal', kSuccessColor),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _historyStat('Absent', '$absentTotal', kErrorColor),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Card(
              elevation: 0,
              color: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  columns: const [
                    DataColumn(label: Text('Student')),
                    DataColumn(label: Text('USN')),
                    DataColumn(label: Text('Match %')),
                    DataColumn(label: Text('Status')),
                    DataColumn(label: Text('Date & Time')),
                  ],
                  rows: records.map((rec) {
                    return DataRow(
                      cells: [
                        DataCell(Text(rec.studentName,
                            style: const TextStyle(fontWeight: FontWeight.w600))),
                        DataCell(Text(rec.usn)),
                        DataCell(Text('${rec.matchPercentage.toStringAsFixed(1)}%')),
                        DataCell(
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: (rec.isPresent ? kSuccessColor : kErrorColor)
                                  .withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              rec.attendanceStatus,
                              style: TextStyle(
                                color: rec.isPresent ? kSuccessColor : kErrorColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        DataCell(Text(_formatDate(rec.recordedAt))),
                      ],
                    );
                  }).toList(),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _historyStat(String label, String count, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
          Text(
            count,
            style: TextStyle(
              color: color,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
