export class FacultyRepository {
  constructor(db) {
    this.db = db;
  }

  create(faculty) {
    this.db
      .prepare(
        `INSERT INTO faculty_accounts (
          faculty_id, name, email, password_hash, role, department, is_active, created_at, updated_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`
      )
      .run(
        faculty.faculty_id,
        faculty.name,
        faculty.email,
        faculty.password_hash,
        faculty.role,
        faculty.department ?? null,
        faculty.is_active ? 1 : 0,
        faculty.created_at,
        faculty.updated_at
      );
    return this.findPublicById(faculty.faculty_id);
  }

  findByEmailForAuth(email) {
    return this.db
      .prepare(
        `SELECT faculty_id, name, email, password_hash, role, department, is_active, created_at, updated_at
         FROM faculty_accounts
         WHERE email = ?`
      )
      .get(email);
  }

  findPublicById(facultyId) {
    return this.db
      .prepare(
        `SELECT faculty_id, name, email, role, department, is_active, created_at, updated_at
         FROM faculty_accounts
         WHERE faculty_id = ?`
      )
      .get(facultyId);
  }
}
