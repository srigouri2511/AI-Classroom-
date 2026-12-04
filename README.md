# Contineo AI Classroom Attendance System

Unified multi-application architecture with **WP1 (Student App)**, **WP2 (Faculty App)**, a **Shared Backend API**, and a **Single Shared Relational Database**.

## Project Structure

```text
e:/Ai classroom/
├── student_app/        # WP1 - Flutter Android Student Enrolment App
├── faculty_app/        # WP2 - Flutter Android Faculty Attendance App
├── backend/            # Shared Node.js REST API, Auth, Encryption & Face Matching
└── database/           # Single shared SQLite schema & relational ER docs
```

## Shared Database Entities (`database/schema.sql`)
1. `students` — `student_id`, `name`, `usn` (unique), `email` (unique), `registration_date`, `consent_granted`, `consent_timestamp`, `face_vector_encrypted` (AES-256-GCM), `face_vector_dim`, `face_model_version`
2. `faculty_accounts` — `faculty_id`, `name`, `email` (unique), `password_hash` (salted `scrypt`), `role` (`FACULTY` | `HOD` | `ADMIN`)
3. `classes` + `class_students` — `class_id`, `class_code` (unique), `class_name`, `faculty_id` (FK), and normalized student roster (`student_list`)
4. `attendance` — `attendance_id`, `session_id`, `class_id` (FK), `student_id` (FK), `usn`, `match_percentage`, `attendance_status` (`Present` | `Absent`), `recorded_at`, `recorded_by_faculty_id` (FK)

## Key Backend Endpoints (`/api/v1`)
- `GET /api/v1/health` — Backend and shared DB health check
- `POST /api/v1/auth/faculty/register` — Register faculty account (salted `scrypt`)
- `POST /api/v1/auth/faculty/login` — Faculty login (JWT)
- `POST /api/v1/auth/student/login` — Student login (email + USN -> JWT)
- `GET /api/v1/auth/me` — Inspect current authenticated token
- `POST /api/v1/students/register` — WP1 student registration (requires consent, prevents duplicate USN/email, encrypts face vectors)
- `GET /api/v1/students` & `GET /api/v1/students/:studentId` — Student profiles (never returns raw face vectors)
- `PUT /api/v1/students/:studentId/face-vectors` — Update student face vectors
- `POST /api/v1/classes`, `GET /api/v1/classes`, `GET /api/v1/classes/:classId` — Faculty class creation & retrieval
- `POST /api/v1/classes/:classId/students`, `DELETE /api/v1/classes/:classId/students/:studentId` — Manage class roster
- `POST /api/v1/attendance/match-face` — Match classroom probe vectors against class roster (`match_percentage`)
- `POST /api/v1/attendance/generate` — Generate atomic `Present`/`Absent` attendance records
- `GET /api/v1/attendance/class/:classId` & `GET /api/v1/attendance/student/:studentId` — Attendance queries

## Running the Backend & Tests

```powershell
cd "e:\Ai classroom\backend"
npm test
npm run seed
npm start
```
