import test from 'node:test';
import assert from 'node:assert/strict';
import { createApp } from '../src/app.js';

function makeVector(seed, dim = 16) {
  const vec = [];
  for (let i = 0; i < dim; i++) {
    vec.push(Number(Math.sin(seed * (i + 1) + 0.25).toFixed(6)));
  }
  return vec;
}

async function requestJson(baseUrl, path, { method = 'GET', token = null, body = null } = {}) {
  const headers = { 'Content-Type': 'application/json' };
  if (token) {
    headers.Authorization = `Bearer ${token}`;
  }
  const res = await fetch(`${baseUrl}${path}`, {
    method,
    headers,
    body: body !== null ? JSON.stringify(body) : undefined,
  });
  const data = await res.json();
  return { status: res.status, data };
}

test('End-to-end shared database flow for WP1 (Student App) and WP2 (Faculty App)', async (t) => {
  const app = createApp({
    nodeEnv: 'test',
    dbPath: ':memory:',
    jwtSecret: 'test-jwt-secret-key-at-least-32-chars-long',
    faceEncryptionKey: 'test-aes-encryption-key-32-chars-min',
    faceMatchThreshold: 75,
  });

  await new Promise((resolve) => app.server.listen(0, resolve));
  const { port } = app.server.address();
  const baseUrl = `http://127.0.0.1:${port}/api/v1`;

  t.after(async () => {
    await app.close();
  });

  // 1. Health & DB check
  const health = await requestJson(baseUrl, '/health');
  assert.equal(health.status, 200);
  assert.equal(health.data.database, 'connected');

  // 2. WP1 Student registration requires explicit consent
  const noConsent = await requestJson(baseUrl, '/students/register', {
    method: 'POST',
    body: {
      name: 'Aarav Sharma',
      usn: '1CR21CS001',
      email: 'aarav@contineo.edu',
      password: 'StudentPassword!1',
      consent_granted: false,
      face_vectors: [makeVector(1.5)],
    },
  });
  assert.equal(noConsent.status, 400);

  // 2b. Rejects mixed/inconsistent face vectors across the 10 photos
  const inconsistentPhotos = await requestJson(baseUrl, '/students/register', {
    method: 'POST',
    body: {
      name: 'Mixed Photos',
      usn: '1CR21CS777',
      email: 'mixed@contineo.edu',
      password: 'StudentPassword!1',
      consent_granted: true,
      face_vectors: [makeVector(1.5), makeVector(25.4)],
    },
  });
  assert.equal(inconsistentPhotos.status, 400);

  // 3. WP1 Registers a student with 10 validated face vectors in the shared database
  const student1Vec = makeVector(1.5);
  const tenVectors = Array.from({ length: 10 }, (_, idx) =>
    makeVector(1.5 + idx * 0.005)
  );
  const s1Res = await requestJson(baseUrl, '/students/register', {
    method: 'POST',
    body: {
      name: 'Aarav Sharma',
      usn: '1cr21cs001',
      email: 'Aarav@Contineo.edu',
      password: 'StudentPassword!1',
      consent_granted: true,
      face_vectors: tenVectors,
    },
  });
  assert.equal(s1Res.status, 201);
  assert.equal(s1Res.data.student.usn, '1CR21CS001');
  assert.equal(s1Res.data.student.email, 'aarav@contineo.edu');
  assert.equal(s1Res.data.student.has_face_data, true);
  assert.equal(s1Res.data.student.face_vector_count, 10);
  assert.equal(s1Res.data.student.registration_status, 'REGISTERED');
  assert.equal(s1Res.data.student.face_vector_encrypted, undefined);
  const student1Id = s1Res.data.student.student_id;
  const student1Token = s1Res.data.token;

  // Verify face vector is encrypted at rest inside SQLite
  const rawStudentRow = app.db
    .prepare('SELECT face_vector_encrypted FROM students WHERE student_id = ?')
    .get(student1Id);
  assert.ok(rawStudentRow.face_vector_encrypted);
  assert.equal(rawStudentRow.face_vector_encrypted.split(':').length, 3);
  assert.ok(!rawStudentRow.face_vector_encrypted.includes(String(student1Vec[0])));

  // 4. Duplicate check endpoint + duplicate prevention (USN, Email, and Face Records)
  const preCheckDupFace = await requestJson(baseUrl, '/students/check-duplicate', {
    method: 'POST',
    body: {
      usn: '1CR21CS088',
      email: 'brandnew@contineo.edu',
      face_vectors: [student1Vec],
    },
  });
  assert.equal(preCheckDupFace.status, 200);
  assert.equal(preCheckDupFace.data.is_duplicate, true);
  assert.equal(preCheckDupFace.data.duplicate_face, true);
  assert.equal(preCheckDupFace.data.duplicate_usn, false);

  const dupFaceRegister = await requestJson(baseUrl, '/students/register', {
    method: 'POST',
    body: {
      name: 'Impostor Student',
      usn: '1CR21CS088',
      email: 'brandnew@contineo.edu',
      password: 'StudentPassword!1',
      consent_granted: true,
      face_vectors: [student1Vec],
    },
  });
  assert.equal(dupFaceRegister.status, 409);

  const dupUsn = await requestJson(baseUrl, '/students/register', {
    method: 'POST',
    body: {
      name: 'Duplicate USN',
      usn: '1CR21CS001',
      email: 'other@contineo.edu',
      password: 'StudentPassword!1',
      consent_granted: true,
      face_vectors: [makeVector(3.1)],
    },
  });
  assert.equal(dupUsn.status, 409);

  const dupEmail = await requestJson(baseUrl, '/students/register', {
    method: 'POST',
    body: {
      name: 'Duplicate Email',
      usn: '1CR21CS099',
      email: 'aarav@contineo.edu',
      password: 'StudentPassword!1',
      consent_granted: true,
      face_vectors: [makeVector(3.2)],
    },
  });
  assert.equal(dupEmail.status, 409);

  const student2Vec = makeVector(6.8);
  const s2Res = await requestJson(baseUrl, '/students/register', {
    method: 'POST',
    body: {
      name: 'Diya Nair',
      usn: '1CR21CS002',
      email: 'diya@contineo.edu',
      password: 'StudentPassword!2',
      consent_granted: true,
      face_vectors: [student2Vec],
    },
  });
  assert.equal(s2Res.status, 201);
  const student2Id = s2Res.data.student.student_id;

  const student3Vec = makeVector(12.3);
  const s3Res = await requestJson(baseUrl, '/students/register', {
    method: 'POST',
    body: {
      name: 'Rohan Verma',
      usn: '1CR21CS003',
      email: 'rohan@contineo.edu',
      password: 'StudentPassword!3',
      consent_granted: true,
      face_vectors: [student3Vec],
    },
  });
  assert.equal(s3Res.status, 201);
  const student3Id = s3Res.data.student.student_id;

  // 5. WP2 Faculty registration & secure login
  const facReg = await requestJson(baseUrl, '/auth/faculty/register', {
    method: 'POST',
    body: {
      name: 'Dr. Ananya Rao',
      email: 'ananya.rao@contineo.edu',
      password: 'SecurePassword!2026',
      role: 'FACULTY',
      department: 'CSE',
    },
  });
  assert.equal(facReg.status, 201);
  assert.equal(facReg.data.faculty.password_hash, undefined);

  const rawFacRow = app.db
    .prepare('SELECT password_hash FROM faculty_accounts WHERE faculty_id = ?')
    .get(facReg.data.faculty.faculty_id);
  assert.ok(rawFacRow.password_hash.startsWith('scrypt$'));

  const badLogin = await requestJson(baseUrl, '/auth/faculty/login', {
    method: 'POST',
    body: { email: 'ananya.rao@contineo.edu', password: 'WrongPassword' },
  });
  assert.equal(badLogin.status, 401);

  const facLogin = await requestJson(baseUrl, '/auth/faculty/login', {
    method: 'POST',
    body: {
      email: 'ananya.rao@contineo.edu',
      password: 'SecurePassword!2026',
    },
  });
  assert.equal(facLogin.status, 200);
  const facultyToken = facLogin.data.token;

  // 6. Role isolation: Student token cannot create classes
  const forbiddenClassCreate = await requestJson(baseUrl, '/classes', {
    method: 'POST',
    token: student1Token,
    body: {
      class_code: 'CS501',
      class_name: 'AI Attendance',
    },
  });
  assert.equal(forbiddenClassCreate.status, 403);

  // 7. WP2 Faculty creates a class with enrolled students from WP1
  const createClass = await requestJson(baseUrl, '/classes', {
    method: 'POST',
    token: facultyToken,
    body: {
      class_code: 'CS501-A',
      class_name: 'Artificial Intelligence',
      semester: 'Sem 5',
      student_usns: ['1CR21CS001', '1CR21CS002'],
    },
  });
  assert.equal(createClass.status, 201);
  assert.equal(createClass.data.class.student_list.length, 2);
  const classId = createClass.data.class.class_id;

  // Roster management: add student 3 then verify
  const addRoster = await requestJson(baseUrl, `/classes/${classId}/students`, {
    method: 'POST',
    token: facultyToken,
    body: { student_ids: [student3Id] },
  });
  assert.equal(addRoster.status, 200);
  assert.equal(addRoster.data.class.student_list.length, 3);

  // Remove student 3 so class has 2 enrolled students
  const removeRoster = await requestJson(
    baseUrl,
    `/classes/${classId}/students/${student3Id}`,
    { method: 'DELETE', token: facultyToken }
  );
  assert.equal(removeRoster.status, 200);
  assert.equal(removeRoster.data.class.student_list.length, 2);

  // 8. Unenrolled student cannot be marked in attendance
  const unenrolledMatch = await requestJson(baseUrl, '/attendance/generate', {
    method: 'POST',
    token: facultyToken,
    body: {
      class_id: classId,
      matches: [{ student_id: student3Id, match_percentage: 98 }],
    },
  });
  assert.equal(unenrolledMatch.status, 400);

  // 9. WP2 Face matching preview (student 1 appears twice across photos -> deduplicated, unknown vector rejected)
  const unknownVec = makeVector(25.4);
  const matchPreview = await requestJson(baseUrl, '/attendance/match-face', {
    method: 'POST',
    token: facultyToken,
    body: {
      class_id: classId,
      probe_vectors: [student1Vec, student1Vec, unknownVec],
    },
  });
  assert.equal(matchPreview.status, 200);
  assert.equal(matchPreview.data.matched.length, 1);
  assert.equal(matchPreview.data.duplicate_detections.length, 1);
  assert.equal(matchPreview.data.matched[0].student_id, student1Id);
  assert.ok(matchPreview.data.matched[0].match_percentage >= 99);
  assert.equal(matchPreview.data.unmatched_probes.length, 1);
  assert.equal(matchPreview.data.attendance_preview.length, 2);

  // 10. WP2 Generates attendance using face matching -> student 1 Present, student 2 Absent
  const genRes = await requestJson(baseUrl, '/attendance/generate', {
    method: 'POST',
    token: facultyToken,
    body: {
      class_id: classId,
      probe_vectors: [student1Vec],
      recorded_at: '2026-12-02T10:00:00.000Z',
    },
  });
  assert.equal(genRes.status, 201);
  assert.equal(genRes.data.summary.total_students, 2);
  assert.equal(genRes.data.summary.present_count, 1);
  assert.equal(genRes.data.summary.absent_count, 1);

  // Duplicate attendance submission for the same class and date must be rejected (409)
  const duplicateAttendanceRes = await requestJson(
    baseUrl,
    '/attendance/generate',
    {
      method: 'POST',
      token: facultyToken,
      body: {
        class_id: classId,
        probe_vectors: [student1Vec],
        recorded_at: '2026-12-02T11:30:00.000Z',
      },
    }
  );
  assert.equal(duplicateAttendanceRes.status, 409);

  const s1Record = genRes.data.records.find((r) => r.student_id === student1Id);
  const s2Record = genRes.data.records.find((r) => r.student_id === student2Id);
  assert.equal(s1Record.attendance_status, 'Present');
  assert.ok(s1Record.match_percentage >= 99);
  assert.equal(s2Record.attendance_status, 'Absent');
  assert.equal(s2Record.match_percentage, 0);

  // 11. Class attendance retrieval filtered by date
  const classAttendance = await requestJson(
    baseUrl,
    `/attendance/class/${classId}?date=2026-12-02`,
    { token: facultyToken }
  );
  assert.equal(classAttendance.status, 200);
  assert.equal(classAttendance.data.records.length, 2);

  // 12. WP1 Student logs in with email & password and reads attendance from SAME database
  const badStudentLogin = await requestJson(baseUrl, '/auth/student/login', {
    method: 'POST',
    body: {
      email: 'aarav@contineo.edu',
      password: 'WrongPassword',
    },
  });
  assert.equal(badStudentLogin.status, 401);

  const studentLogin = await requestJson(baseUrl, '/auth/student/login', {
    method: 'POST',
    body: {
      email: 'aarav@contineo.edu',
      password: 'StudentPassword!1',
    },
  });
  assert.equal(studentLogin.status, 200);

  const studentHistory = await requestJson(
    baseUrl,
    `/attendance/student/${student1Id}`,
    { token: studentLogin.data.token }
  );
  assert.equal(studentHistory.status, 200);
  assert.equal(studentHistory.data.records.length, 1);
  assert.equal(studentHistory.data.records[0].attendance_status, 'Present');
  assert.equal(studentHistory.data.records[0].class_code, 'CS501-A');

  // 13. Student updates face vectors with consent
  const updatedVec = makeVector(9.9);
  const updateVecRes = await requestJson(
    baseUrl,
    `/students/${student1Id}/face-vectors`,
    {
      method: 'PUT',
      token: studentLogin.data.token,
      body: {
        consent_granted: true,
        face_vectors: [updatedVec],
      },
    }
  );
  assert.equal(updateVecRes.status, 200);
  assert.equal(updateVecRes.data.student.has_face_data, true);
});
