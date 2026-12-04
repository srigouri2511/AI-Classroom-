import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/faculty_models.dart';
import '../services/faculty_api_service.dart';
import '../utils/constants.dart';
import 'class_detail_screen.dart';
import 'faculty_login_screen.dart';

class ClassListScreen extends StatefulWidget {
  const ClassListScreen({super.key});

  @override
  State<ClassListScreen> createState() => _ClassListScreenState();
}

class _ClassListScreenState extends State<ClassListScreen> {
  late Future<List<Classroom>> _classesFuture;

  @override
  void initState() {
    super.initState();
    _classesFuture = context.read<FacultyApiService>().fetchClasses();
  }

  void _reload() {
    setState(() {
      _classesFuture = context.read<FacultyApiService>().fetchClasses();
    });
  }

  Future<void> _openCreateClassDialog() async {
    final created = await showDialog<Classroom>(
      context: context,
      builder: (_) => const _CreateClassDialog(),
    );
    if (created != null && mounted) {
      _reload();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: kSuccessColor,
          content: Text('Created class ${created.classCode}.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final faculty = context.watch<FacultyApiService>().currentFaculty;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              faculty != null ? 'Classes • ${faculty.name}' : 'Classes',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const Text(
              'Contineo Faculty Console • WP2',
              style: TextStyle(fontSize: 11.5, color: kPrimaryColor),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _reload,
          ),
          IconButton(
            tooltip: 'Logout',
            icon: const Icon(Icons.logout),
            onPressed: () {
              context.read<FacultyApiService>().logout();
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (_) => const FacultyLoginScreen()),
              );
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openCreateClassDialog,
        backgroundColor: kPrimaryColor,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Create Class'),
      ),
      body: FutureBuilder<List<Classroom>>(
        future: _classesFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Error loading classes: ${snapshot.error}'),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: _reload,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            );
          }

          final classes = snapshot.data ?? const [];
          final totalEnrollments = classes.fold<int>(
              0, (sum, cls) => sum + cls.studentList.length);

          if (classes.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 380),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.class_outlined,
                        size: 56,
                        color: kTextSecondary,
                      ),
                      const SizedBox(height: 12),
                      const Text('No Classes Found', style: kSubheadStyle),
                      const SizedBox(height: 6),
                      const Text(
                        'Create your first class and assign students registered in WP1.',
                        textAlign: TextAlign.center,
                        style: kBodyStyle,
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        onPressed: _openCreateClassDialog,
                        icon: const Icon(Icons.add),
                        label: const Text('Create New Class'),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 92),
                children: [
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [kPrimaryDarkColor, kPrimaryColor],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Faculty Dashboard',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${classes.length} Active Classes • $totalEnrollments Class Enrollments',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.analytics_outlined,
                          color: Colors.white70,
                          size: 36,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  ...classes.map(
                    (cls) => Card(
                      elevation: 0,
                      color: Colors.white,
                      margin: const EdgeInsets.only(bottom: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: const BorderSide(color: Color(0xFFE2E8F0)),
                      ),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 10),
                        leading: CircleAvatar(
                          backgroundColor: kPrimaryColor.withValues(alpha: 0.1),
                          child: const Icon(Icons.menu_book_rounded,
                              color: kPrimaryColor),
                        ),
                        title: Text(
                          '${cls.classCode} • ${cls.className}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          'Enrolled Students: ${cls.studentList.length}'
                          '${cls.semester != null ? ' • ${cls.semester}' : ''}',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  ClassDetailScreen(classId: cls.classId),
                            ),
                          );
                          if (mounted) _reload();
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _CreateClassDialog extends StatefulWidget {
  const _CreateClassDialog();

  @override
  State<_CreateClassDialog> createState() => _CreateClassDialogState();
}

class _CreateClassDialogState extends State<_CreateClassDialog> {
  final _formKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();
  final _nameController = TextEditingController();
  final _semesterController = TextEditingController();
  final Set<String> _selectedStudentIds = {};

  late Future<List<RegisteredStudent>> _studentsFuture;
  bool _isSaving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _studentsFuture =
        context.read<FacultyApiService>().fetchRegisteredStudents();
  }

  @override
  void dispose() {
    _codeController.dispose();
    _nameController.dispose();
    _semesterController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      final cls = await context.read<FacultyApiService>().createClass(
            classCode: _codeController.text.trim(),
            className: _nameController.text.trim(),
            semester: _semesterController.text.trim(),
            studentIds: _selectedStudentIds.toList(),
          );
      if (!mounted) return;
      Navigator.pop(context, cls);
    } on FacultyApiException catch (err) {
      setState(() => _error = err.message);
    } catch (_) {
      setState(() => _error = 'Failed to save class.');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Create New Class'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _codeController,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Class Code',
                    hintText: 'CS501-A',
                  ),
                  validator: (v) =>
                      v == null || v.trim().length < 2 ? 'Required' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    labelText: 'Class Name',
                    hintText: 'Artificial Intelligence',
                  ),
                  validator: (v) =>
                      v == null || v.trim().length < 2 ? 'Required' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _semesterController,
                  decoration: const InputDecoration(
                    labelText: 'Semester (optional)',
                    hintText: 'Sem 5',
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Enroll Registered WP1 Students',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                ),
                const SizedBox(height: 8),
                FutureBuilder<List<RegisteredStudent>>(
                  future: _studentsFuture,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Padding(
                        padding: EdgeInsets.all(12),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    if (snapshot.hasError) {
                      return Text('Failed to load students: ${snapshot.error}');
                    }
                    final students = snapshot.data ?? const [];
                    if (students.isEmpty) {
                      return const Text(
                        'No students registered via WP1 yet.',
                        style: kBodyStyle,
                      );
                    }
                    return ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 180),
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: students.length,
                        itemBuilder: (context, index) {
                          final s = students[index];
                          final checked =
                              _selectedStudentIds.contains(s.studentId);
                          return CheckboxListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            value: checked,
                            title: Text(s.name),
                            subtitle: Text(s.usn),
                            onChanged: (val) {
                              setState(() {
                                if (val == true) {
                                  _selectedStudentIds.add(s.studentId);
                                } else {
                                  _selectedStudentIds.remove(s.studentId);
                                }
                              });
                            },
                          );
                        },
                      ),
                    );
                  },
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(_error!, style: const TextStyle(color: kErrorColor)),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _isSaving ? null : _submit,
          style: ElevatedButton.styleFrom(minimumSize: const Size(120, 44)),
          child: _isSaving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Save Class'),
        ),
      ],
    );
  }
}
