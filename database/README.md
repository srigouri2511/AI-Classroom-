# Shared Database Architecture

This directory holds the **single shared relational database schema** used by both **WP1 (Student App)** and **WP2 (Faculty App)** via the unified backend API.

## Entity Relationship Diagram

```mermaid
erDiagram
    STUDENTS ||--o{ CLASS_STUDENTS : "enrolled in"
    CLASSES ||--o{ CLASS_STUDENTS : "contains"
    FACULTY_ACCOUNTS ||--o{ CLASSES : "teaches"
    CLASSES ||--o{ ATTENDANCE : "records"
    STUDENTS ||--o{ ATTENDANCE : "has"
    CLASS_STUDENTS ||--o{ ATTENDANCE : "validates enrollment"
    FACULTY_ACCOUNTS ||--o{ ATTENDANCE : "generates"

    STUDENTS {
        text student_id PK
        text name
        text usn UK
        text email UK
        text password_hash
        text registration_date
        integer consent_granted
        text consent_timestamp
        text face_vector_encrypted
        integer face_vector_dim
        text face_model_version
    }

    FACULTY_ACCOUNTS {
        text faculty_id PK
        text name
        text email UK
        text password_hash
        text role
        text department
        integer is_active
    }

    CLASSES {
        text class_id PK
        text class_code UK
        text class_name
        text faculty_id FK
        text semester
    }

    CLASS_STUDENTS {
        text class_id PK,FK
        text student_id PK,FK
        text enrolled_at
    }

    ATTENDANCE {
        text attendance_id PK
        text session_id
        text class_id FK
        text student_id FK
        text usn
        real match_percentage
        text attendance_status
        text recorded_at
        text recorded_by_faculty_id FK
    }
```

## Security & Integrity Notes
- `PRAGMA foreign_keys = ON` is enforced on every database connection.
- `students.usn` and `students.email` are unique (case-insensitive) to prevent duplicate student registration.
- `students.face_vector_encrypted` stores AES-256-GCM encrypted embedding vectors (`iv:authTag:ciphertext`), never plain biometric data.
- `faculty_accounts.password_hash` uses salted `scrypt` hashes (`scrypt$<salt>$<hash>`).
- `attendance` enforces a composite foreign key `(class_id, student_id)` referencing `class_students` so attendance can only be generated for enrolled students.
