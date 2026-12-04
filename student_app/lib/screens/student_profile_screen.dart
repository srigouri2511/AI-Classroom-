import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../routes/router.dart';
import '../services/student_api_service.dart';
import '../utils/constants.dart';

class StudentProfileScreen extends StatefulWidget {
  const StudentProfileScreen({super.key});

  @override
  State<StudentProfileScreen> createState() => _StudentProfileScreenState();
}

class _StudentProfileScreenState extends State<StudentProfileScreen> {
  Future<List<Map<String, dynamic>>>? _attendanceFuture;
  bool _isRefreshing = false;

  @override
  void initState() {
    super.initState();
    final api = context.read<StudentApiService>();
    if (api.isAuthenticated) {
      _attendanceFuture = api.fetchMyAttendance();
    }
  }

  Future<void> _refresh() async {
    final api = context.read<StudentApiService>();
    if (!api.isAuthenticated) return;
    setState(() => _isRefreshing = true);
    try {
      await api.refreshMyProfile();
      setState(() {
        _attendanceFuture = api.fetchMyAttendance();
      });
    } finally {
      if (mounted) {
        setState(() => _isRefreshing = false);
      }
    }
  }

  String _formatIsoDate(String iso) {
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return iso;
    return DateFormat.yMMMd().add_jm().format(dt);
  }

  @override
  Widget build(BuildContext context) {
    final api = context.watch<StudentApiService>();
    final student = api.currentStudent;

    if (student == null) {
      return Scaffold(
        body: Center(
          child: ElevatedButton(
            onPressed: () =>
                Navigator.pushReplacementNamed(context, Routes.login),
            child: const Text('Return to Login'),
          ),
        ),
      );
    }

    final isRegistered = student.registrationStatus == 'REGISTERED';

    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'My Registration Data',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            Text(
              'Contineo Student App • WP1',
              style: TextStyle(fontSize: 11.5, color: kPrimaryColor),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _isRefreshing ? null : _refresh,
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Logout',
            onPressed: () {
              api.logout();
              Navigator.pushNamedAndRemoveUntil(
                context,
                Routes.login,
                (route) => false,
              );
            },
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [kPrimaryColor, kAccentColor],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 28,
                            backgroundColor: Colors.white24,
                            child: Text(
                              student.name.isNotEmpty
                                  ? student.name[0].toUpperCase()
                                  : 'S',
                              style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  student.name,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 19,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${student.usn} • ${student.email}',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              student.registrationStatus,
                              style: TextStyle(
                                color: isRegistered
                                    ? kSuccessColor
                                    : kWarningColor,
                                fontWeight: FontWeight.w800,
                                fontSize: 11.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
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
                            const Text('Registration & Biometric Profile',
                                style: kSubheadStyle),
                            const Divider(height: 24),
                            _detailRow('Student Name', student.name),
                            _detailRow('USN', student.usn),
                            _detailRow('Email', student.email),
                            _detailRow(
                              'Registration Status',
                              student.registrationStatus,
                            ),
                            _detailRow(
                              'Registered On',
                              _formatIsoDate(student.registrationDate),
                            ),
                            _detailRow(
                              'Face Vector Profile',
                              student.hasFaceData
                                  ? 'Active (${student.faceVectorDim}-D encrypted)'
                                  : 'Pending',
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    const Text('Attendance History', style: kSubheadStyle),
                    const SizedBox(height: 10),
                    FutureBuilder<List<Map<String, dynamic>>>(
                      future: _attendanceFuture,
                      builder: (context, snapshot) {
                        if (snapshot.connectionState ==
                            ConnectionState.waiting) {
                          return const Padding(
                            padding: EdgeInsets.all(24),
                            child: Center(child: CircularProgressIndicator()),
                          );
                        }
                        if (snapshot.hasError) {
                          return Card(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text(
                                'Could not load attendance: ${snapshot.error}',
                              ),
                            ),
                          );
                        }
                        final records = snapshot.data ?? const [];
                        if (records.isEmpty) {
                          return Card(
                            elevation: 0,
                            color: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                              side: const BorderSide(color: Color(0xFFE2E8F0)),
                            ),
                            child: const Padding(
                              padding: EdgeInsets.all(18),
                              child: Text(
                                'No classroom attendance sessions recorded yet.',
                                style: kBodyStyle,
                              ),
                            ),
                          );
                        }

                        final presentTotal = records
                            .where((r) => r['attendance_status'] == 'Present')
                            .length;
                        final rate = (presentTotal / records.length) * 100;

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: _summaryTile(
                                    'Sessions',
                                    '${records.length}',
                                    kPrimaryColor,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _summaryTile(
                                    'Present',
                                    '$presentTotal',
                                    kSuccessColor,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _summaryTile(
                                    'Rate',
                                    '${rate.toStringAsFixed(0)}%',
                                    kAccentColor,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            ...records.map((rec) {
                              final present =
                                  rec['attendance_status'] == 'Present';
                              return Card(
                                elevation: 0,
                                color: Colors.white,
                                margin: const EdgeInsets.only(bottom: 10),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: const BorderSide(
                                      color: Color(0xFFE2E8F0)),
                                ),
                                child: ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: (present
                                            ? kSuccessColor
                                            : kErrorColor)
                                        .withValues(alpha: 0.12),
                                    child: Icon(
                                      present ? Icons.check : Icons.close,
                                      color: present
                                          ? kSuccessColor
                                          : kErrorColor,
                                    ),
                                  ),
                                  title: Text(
                                    '${rec['class_code'] ?? ''} • ${rec['class_name'] ?? ''}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Text(
                                    '${_formatIsoDate(rec['recorded_at'].toString())} • Match: ${rec['match_percentage']}%',
                                  ),
                                  trailing: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: (present
                                              ? kSuccessColor
                                              : kErrorColor)
                                          .withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      rec['attendance_status'].toString(),
                                      style: TextStyle(
                                        color: present
                                            ? kSuccessColor
                                            : kErrorColor,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }),
                          ],
                        );
                      },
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

  Widget _summaryTile(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 12, color: kTextSecondary)),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 145,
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
