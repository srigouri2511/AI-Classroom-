export class StudentRepository {
  constructor(db) {
    this.db = db;
  }

  create(student) {
    const stmt = this.db.prepare(`
      INSERT INTO students (
        student_id, name, usn, email, password_hash, registration_date,
        consent_granted, consent_timestamp,
        face_vector_encrypted, face_vector_dim, face_model_version,
        created_at, updated_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    `);
    stmt.run(
      student.student_id,
      student.name,
      student.usn,
      student.email,
      student.password_hash,
      student.registration_date,
      student.consent_granted ? 1 : 0,
      student.consent_timestamp ?? null,
      student.face_vector_encrypted,
      student.face_vector_dim,
      student.face_model_version,
      student.created_at,
      student.updated_at
    );
    return this.findPublicById(student.student_id);
  }

  findByEmailForAuth(email) {
    return this.db
      .prepare(
        `SELECT student_id, name, usn, email, password_hash, registration_date,
                consent_granted, consent_timestamp, face_vector_dim, face_model_version,
                created_at, updated_at
         FROM students
         WHERE email = ?`
      )
      .get(email);
  }

  findByUsnOrEmail(usn, email) {
    return this.db
      .prepare(
        `SELECT student_id, name, usn, email, registration_date,
                consent_granted, consent_timestamp, face_vector_dim, face_model_version
         FROM students
         WHERE usn = ? OR email = ?`
      )
      .get(usn, email);
  }

  findPublicById(studentId) {
    return this.db
      .prepare(
        `SELECT student_id, name, usn, email, registration_date,
                consent_granted, consent_timestamp, face_vector_dim, face_model_version,
                created_at, updated_at
         FROM students
         WHERE student_id = ?`
      )
      .get(studentId);
  }

  findPublicByUsn(usn) {
    return this.db
      .prepare(
        `SELECT student_id, name, usn, email, registration_date,
                consent_granted, consent_timestamp, face_vector_dim, face_model_version,
                created_at, updated_at
         FROM students
         WHERE usn = ?`
      )
      .get(usn);
  }

  findPublicByEmail(email) {
    return this.db
      .prepare(
        `SELECT student_id, name, usn, email, registration_date,
                consent_granted, consent_timestamp, face_vector_dim, face_model_version,
                created_at, updated_at
         FROM students
         WHERE email = ?`
      )
      .get(email);
  }

  listPublicAll() {
    return this.db
      .prepare(
        `SELECT student_id, name, usn, email, registration_date,
                consent_granted, consent_timestamp, face_vector_dim, face_model_version,
                created_at, updated_at
         FROM students
         ORDER BY registration_date DESC`
      )
      .all();
  }

  findByIds(studentIds) {
    if (!studentIds.length) return [];
    const placeholders = studentIds.map(() => '?').join(', ');
    return this.db
      .prepare(
        `SELECT student_id, name, usn, email, registration_date,
                consent_granted, consent_timestamp, face_vector_dim, face_model_version
         FROM students
         WHERE student_id IN (${placeholders})`
      )
      .all(...studentIds);
  }

  findByUsns(usns) {
    if (!usns.length) return [];
    const placeholders = usns.map(() => '?').join(', ');
    return this.db
      .prepare(
        `SELECT student_id, name, usn, email, registration_date,
                consent_granted, consent_timestamp, face_vector_dim, face_model_version
         FROM students
         WHERE usn IN (${placeholders})`
      )
      .all(...usns);
  }

  updateFaceVectors(studentId, { face_vector_encrypted, face_vector_dim, face_model_version, consent_timestamp, updated_at }) {
    const result = this.db
      .prepare(
        `UPDATE students
         SET face_vector_encrypted = ?,
             face_vector_dim = ?,
             face_model_version = ?,
             consent_granted = 1,
             consent_timestamp = COALESCE(?, consent_timestamp),
             updated_at = ?
         WHERE student_id = ?`
      )
      .run(
        face_vector_encrypted,
        face_vector_dim,
        face_model_version,
        consent_timestamp ?? null,
        updated_at,
        studentId
      );
    return result.changes > 0 ? this.findPublicById(studentId) : null;
  }

  findEnrolledWithEncryptedFaces(classId) {
    return this.db
      .prepare(
        `SELECT s.student_id, s.name, s.usn, s.email,
                s.face_vector_encrypted, s.face_vector_dim, s.face_model_version
         FROM class_students cs
         INNER JOIN students s ON s.student_id = cs.student_id
         WHERE cs.class_id = ? AND s.consent_granted = 1
         ORDER BY s.usn ASC`
      )
      .all(classId);
  }

  findAllWithEncryptedFaces() {
    return this.db
      .prepare(
        `SELECT student_id, name, usn, email,
                face_vector_encrypted, face_vector_dim, face_model_version
         FROM students
         WHERE consent_granted = 1`
      )
      .all();
  }
}
