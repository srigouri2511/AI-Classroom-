import { runInTransaction } from '../db/database.js';

export class AttendanceRepository {
  constructor(db) {
    this.db = db;
  }

  createBatch(records) {
    return runInTransaction(this.db, () => {
      const stmt = this.db.prepare(`
        INSERT INTO attendance (
          attendance_id, session_id, class_id, student_id, usn,
          match_percentage, attendance_status, recorded_at, recorded_by_faculty_id
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
      `);

      for (const rec of records) {
        stmt.run(
          rec.attendance_id,
          rec.session_id,
          rec.class_id,
          rec.student_id,
          rec.usn,
          rec.match_percentage,
          rec.attendance_status,
          rec.recorded_at,
          rec.recorded_by_faculty_id
        );
      }

      return this.findBySession(records[0]?.session_id);
    });
  }

  findBySession(sessionId) {
    if (!sessionId) return [];
    return this.db
      .prepare(
        `SELECT a.attendance_id, a.session_id, a.class_id, c.class_code, c.class_name,
                a.student_id, s.name AS student_name, a.usn,
                a.match_percentage, a.attendance_status, a.recorded_at,
                a.recorded_by_faculty_id
         FROM attendance a
         INNER JOIN students s ON s.student_id = a.student_id
         INNER JOIN classes c ON c.class_id = a.class_id
         WHERE a.session_id = ?
         ORDER BY a.usn ASC`
      )
      .all(sessionId);
  }

  findByClass(classId, { date = null, sessionId = null } = {}) {
    if (sessionId) {
      return this.db
        .prepare(
          `SELECT a.attendance_id, a.session_id, a.class_id, c.class_code, c.class_name,
                  a.student_id, s.name AS student_name, a.usn,
                  a.match_percentage, a.attendance_status, a.recorded_at,
                  a.recorded_by_faculty_id
           FROM attendance a
           INNER JOIN students s ON s.student_id = a.student_id
           INNER JOIN classes c ON c.class_id = a.class_id
           WHERE a.class_id = ? AND a.session_id = ?
           ORDER BY a.recorded_at DESC, a.usn ASC`
        )
        .all(classId, sessionId);
    }

    if (date) {
      return this.db
        .prepare(
          `SELECT a.attendance_id, a.session_id, a.class_id, c.class_code, c.class_name,
                  a.student_id, s.name AS student_name, a.usn,
                  a.match_percentage, a.attendance_status, a.recorded_at,
                  a.recorded_by_faculty_id
           FROM attendance a
           INNER JOIN students s ON s.student_id = a.student_id
           INNER JOIN classes c ON c.class_id = a.class_id
           WHERE a.class_id = ? AND substr(a.recorded_at, 1, 10) = ?
           ORDER BY a.recorded_at DESC, a.usn ASC`
        )
        .all(classId, date);
    }

    return this.db
      .prepare(
        `SELECT a.attendance_id, a.session_id, a.class_id, c.class_code, c.class_name,
                a.student_id, s.name AS student_name, a.usn,
                a.match_percentage, a.attendance_status, a.recorded_at,
                a.recorded_by_faculty_id
         FROM attendance a
         INNER JOIN students s ON s.student_id = a.student_id
         INNER JOIN classes c ON c.class_id = a.class_id
         WHERE a.class_id = ?
         ORDER BY a.recorded_at DESC, a.usn ASC`
      )
      .all(classId);
  }

  existsForClassOnDate(classId, dateYYYYMMDD) {
    const row = this.db
      .prepare(
        `SELECT 1 AS found
         FROM attendance
         WHERE class_id = ? AND substr(recorded_at, 1, 10) = ?
         LIMIT 1`
      )
      .get(classId, dateYYYYMMDD);
    return Boolean(row?.found);
  }

  findByStudent(studentId) {
    return this.db
      .prepare(
        `SELECT a.attendance_id, a.session_id, a.class_id, c.class_code, c.class_name,
                a.student_id, a.usn, a.match_percentage, a.attendance_status,
                a.recorded_at, a.recorded_by_faculty_id
         FROM attendance a
         INNER JOIN classes c ON c.class_id = a.class_id
         WHERE a.student_id = ?
         ORDER BY a.recorded_at DESC`
      )
      .all(studentId);
  }
}
