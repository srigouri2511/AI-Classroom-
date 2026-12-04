-- Shared Relational Database Schema for AI Classroom Attendance
-- Single source of truth shared by WP1 (Student App) and WP2 (Faculty App)
-- Engine: SQLite 3 (compatible with PostgreSQL types with minimal adjustments)

PRAGMA foreign_keys = ON;

-- 1. Students
CREATE TABLE IF NOT EXISTS students (
    student_id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    usn TEXT NOT NULL UNIQUE COLLATE NOCASE,
    email TEXT NOT NULL UNIQUE COLLATE NOCASE,
    password_hash TEXT NOT NULL,
    registration_date TEXT NOT NULL,
    consent_granted INTEGER NOT NULL DEFAULT 1 CHECK (consent_granted IN (0, 1)),
    consent_timestamp TEXT,
    face_vector_encrypted TEXT NOT NULL,
    face_vector_dim INTEGER NOT NULL CHECK (face_vector_dim > 0),
    face_model_version TEXT NOT NULL DEFAULT 'contineo-embed-v1',
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
);

-- 2. Faculty Accounts
CREATE TABLE IF NOT EXISTS faculty_accounts (
    faculty_id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    email TEXT NOT NULL UNIQUE COLLATE NOCASE,
    password_hash TEXT NOT NULL,
    role TEXT NOT NULL DEFAULT 'FACULTY' CHECK (role IN ('FACULTY', 'HOD', 'ADMIN')),
    department TEXT,
    is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1)),
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
);

-- 3. Classes
CREATE TABLE IF NOT EXISTS classes (
    class_id TEXT PRIMARY KEY,
    class_code TEXT NOT NULL UNIQUE COLLATE NOCASE,
    class_name TEXT NOT NULL,
    faculty_id TEXT NOT NULL,
    semester TEXT,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL,
    FOREIGN KEY (faculty_id)
        REFERENCES faculty_accounts(faculty_id)
        ON DELETE RESTRICT
        ON UPDATE CASCADE
);

-- 3b. Class <-> Student Enrollment Junction (normalized student_list)
CREATE TABLE IF NOT EXISTS class_students (
    class_id TEXT NOT NULL,
    student_id TEXT NOT NULL,
    enrolled_at TEXT NOT NULL,
    PRIMARY KEY (class_id, student_id),
    FOREIGN KEY (class_id)
        REFERENCES classes(class_id)
        ON DELETE CASCADE
        ON UPDATE CASCADE,
    FOREIGN KEY (student_id)
        REFERENCES students(student_id)
        ON DELETE CASCADE
        ON UPDATE CASCADE
);

-- 4. Attendance
CREATE TABLE IF NOT EXISTS attendance (
    attendance_id TEXT PRIMARY KEY,
    session_id TEXT NOT NULL,
    class_id TEXT NOT NULL,
    student_id TEXT NOT NULL,
    usn TEXT NOT NULL,
    match_percentage REAL NOT NULL CHECK (match_percentage >= 0.0 AND match_percentage <= 100.0),
    attendance_status TEXT NOT NULL CHECK (attendance_status IN ('Present', 'Absent')),
    recorded_at TEXT NOT NULL,
    recorded_by_faculty_id TEXT NOT NULL,
    UNIQUE (session_id, class_id, student_id),
    FOREIGN KEY (class_id)
        REFERENCES classes(class_id)
        ON DELETE CASCADE
        ON UPDATE CASCADE,
    FOREIGN KEY (student_id)
        REFERENCES students(student_id)
        ON DELETE CASCADE
        ON UPDATE CASCADE,
    FOREIGN KEY (class_id, student_id)
        REFERENCES class_students(class_id, student_id)
        ON DELETE CASCADE
        ON UPDATE CASCADE,
    FOREIGN KEY (recorded_by_faculty_id)
        REFERENCES faculty_accounts(faculty_id)
        ON DELETE RESTRICT
        ON UPDATE CASCADE
);

-- Performance Indexes
CREATE INDEX IF NOT EXISTS idx_students_usn ON students(usn);
CREATE INDEX IF NOT EXISTS idx_students_email ON students(email);
CREATE INDEX IF NOT EXISTS idx_faculty_email ON faculty_accounts(email);
CREATE INDEX IF NOT EXISTS idx_classes_faculty_id ON classes(faculty_id);
CREATE INDEX IF NOT EXISTS idx_class_students_student_id ON class_students(student_id);
CREATE INDEX IF NOT EXISTS idx_attendance_class_recorded_at ON attendance(class_id, recorded_at);
CREATE INDEX IF NOT EXISTS idx_attendance_student_id ON attendance(student_id);
CREATE INDEX IF NOT EXISTS idx_attendance_session_id ON attendance(session_id);
