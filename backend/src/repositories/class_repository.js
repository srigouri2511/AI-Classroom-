import { runInTransaction } from '../db/database.js';

export class ClassRepository {
  constructor(db) {
    this.db = db;
  }

  create(classRecord, studentIds = []) {
    return runInTransaction(this.db, () => {
      this.db
        .prepare(
          `INSERT INTO classes (
            class_id, class_code, class_name, faculty_id, semester, created_at, updated_at
          ) VALUES (?, ?, ?, ?, ?, ?, ?)`
        )
        .run(
          classRecord.class_id,
          classRecord.class_code,
          classRecord.class_name,
          classRecord.faculty_id,
          classRecord.semester ?? null,
          classRecord.created_at,
          classRecord.updated_at
        );

      if (studentIds.length > 0) {
        const insertRoster = this.db.prepare(
          `INSERT OR IGNORE INTO class_students (class_id, student_id, enrolled_at)
           VALUES (?, ?, ?)`
        );
        for (const studentId of studentIds) {
          insertRoster.run(classRecord.class_id, studentId, classRecord.created_at);
        }
      }

      return this.findByIdWithRoster(classRecord.class_id);
    });
  }

  findByCode(classCode) {
    return this.db
      .prepare(
        `SELECT class_id, class_code, class_name, faculty_id, semester, created_at, updated_at
         FROM classes
         WHERE class_code = ?`
      )
      .get(classCode);
  }

  findRawById(classId) {
    return this.db
      .prepare(
        `SELECT class_id, class_code, class_name, faculty_id, semester, created_at, updated_at
         FROM classes
         WHERE class_id = ?`
      )
      .get(classId);
  }

  findByIdWithRoster(classId) {
    const cls = this.db
      .prepare(
        `SELECT c.class_id, c.class_code, c.class_name, c.faculty_id,
                f.name AS faculty_name, f.email AS faculty_email,
                c.semester, c.created_at, c.updated_at
         FROM classes c
         INNER JOIN faculty_accounts f ON f.faculty_id = c.faculty_id
         WHERE c.class_id = ?`
      )
      .get(classId);

    if (!cls) return null;

    const students = this.db
      .prepare(
        `SELECT s.student_id, s.name, s.usn, s.email, cs.enrolled_at
         FROM class_students cs
         INNER JOIN students s ON s.student_id = cs.student_id
         WHERE cs.class_id = ?
         ORDER BY s.usn ASC`
      )
      .all(classId);

    return {
      ...cls,
      student_count: students.length,
      student_list: students,
    };
  }

  listAll({ facultyId = null } = {}) {
    const rows = facultyId
      ? this.db
          .prepare(
            `SELECT c.class_id, c.class_code, c.class_name, c.faculty_id,
                    f.name AS faculty_name, c.semester, c.created_at, c.updated_at
             FROM classes c
             INNER JOIN faculty_accounts f ON f.faculty_id = c.faculty_id
             WHERE c.faculty_id = ?
             ORDER BY c.created_at DESC`
          )
          .all(facultyId)
      : this.db
          .prepare(
            `SELECT c.class_id, c.class_code, c.class_name, c.faculty_id,
                    f.name AS faculty_name, c.semester, c.created_at, c.updated_at
             FROM classes c
             INNER JOIN faculty_accounts f ON f.faculty_id = c.faculty_id
             ORDER BY c.created_at DESC`
          )
          .all();

    return rows.map((cls) => this.findByIdWithRoster(cls.class_id));
  }

  addStudents(classId, studentIds, enrolledAt) {
    runInTransaction(this.db, () => {
      const insertRoster = this.db.prepare(
        `INSERT OR IGNORE INTO class_students (class_id, student_id, enrolled_at)
         VALUES (?, ?, ?)`
      );
      for (const studentId of studentIds) {
        insertRoster.run(classId, studentId, enrolledAt);
      }
      this.db
        .prepare(`UPDATE classes SET updated_at = ? WHERE class_id = ?`)
        .run(enrolledAt, classId);
    });
    return this.findByIdWithRoster(classId);
  }

  removeStudent(classId, studentId, updatedAt) {
    const res = this.db
      .prepare(`DELETE FROM class_students WHERE class_id = ? AND student_id = ?`)
      .run(classId, studentId);
    if (res.changes > 0) {
      this.db
        .prepare(`UPDATE classes SET updated_at = ? WHERE class_id = ?`)
        .run(updatedAt, classId);
    }
    return res.changes > 0;
  }
}
