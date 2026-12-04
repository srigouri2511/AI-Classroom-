import test from 'node:test';
import assert from 'node:assert/strict';
import { createApp } from '../src/app.js';

/**
 * Generates a realistic synthetic 24x24 face patch with distinct identity geometry
 * (eye spacing, brow thickness, nose bridge width, jaw contour) AND expression
 * deformations (neutral, smile, open-mouth surprise, frown/squint, yaw, pitch, lighting)
 * using the exact same 128-D Z-normalized structure + 2x2 HOG descriptor as WP1 & WP2.
 */
function renderFaceEmbedding(identity, expression) {
  const gray = new Array(24 * 24).fill(0);

  const exprParams = {
    neutral: { mouthCurve: 0.0, mouthOpen: 0.0, browLift: 0.0, eyeSquint: 0.0, dx: 0, dy: 0, gain: 1.0, bias: 0 },
    smile: { mouthCurve: -1.4, mouthOpen: 0.4, browLift: 0.2, eyeSquint: 0.35, dx: 0, dy: 0, gain: 1.0, bias: 5 },
    laugh: { mouthCurve: -1.8, mouthOpen: 1.2, browLift: 0.4, eyeSquint: 0.5, dx: 0, dy: -0.4, gain: 1.05, bias: 0 },
    surprised: { mouthCurve: 0.0, mouthOpen: 1.8, browLift: 1.3, eyeSquint: -0.3, dx: 0, dy: 0, gain: 1.0, bias: 0 },
    frown: { mouthCurve: 1.3, mouthOpen: 0.0, browLift: -0.9, eyeSquint: 0.4, dx: 0, dy: 0, gain: 0.95, bias: -5 },
    yaw_left: { mouthCurve: -0.3, mouthOpen: 0.0, browLift: 0.0, eyeSquint: 0.0, dx: -1.1, dy: 0, gain: 1.0, bias: 0 },
    yaw_right: { mouthCurve: -0.3, mouthOpen: 0.0, browLift: 0.0, eyeSquint: 0.0, dx: 1.1, dy: 0, gain: 1.0, bias: 0 },
    pitch_up: { mouthCurve: 0.0, mouthOpen: 0.0, browLift: 0.2, eyeSquint: 0.0, dx: 0, dy: -0.9, gain: 1.0, bias: 0 },
    pitch_down: { mouthCurve: 0.0, mouthOpen: 0.0, browLift: -0.1, eyeSquint: 0.0, dx: 0, dy: 0.9, gain: 1.0, bias: 0 },
    dim_light: { mouthCurve: -0.5, mouthOpen: 0.2, browLift: 0.0, eyeSquint: 0.1, dx: 0.2, dy: 0, gain: 0.65, bias: -35 },
    bright_light: { mouthCurve: -0.8, mouthOpen: 0.3, browLift: 0.1, eyeSquint: 0.2, dx: -0.2, dy: 0, gain: 1.25, bias: 30 },
  }[expression];

  for (let y = 0; y < 24; y++) {
    for (let x = 0; x < 24; x++) {
      const fx = x - exprParams.dx;
      const fy = y - exprParams.dy;

      // Base oval skin tone + identity cheek/forehead shading
      const cx = (fx - 11.5) / identity.faceWidth;
      const cy = (fy - 12.0) / identity.faceHeight;
      const inFace = cx * cx + cy * cy <= 1.0;
      let val = inFace ? identity.skinTone - 18 * (cx * cx) : identity.bgTone;

      // Eyes
      const eyeY = identity.eyeY;
      const leftEyeX = 11.5 - identity.eyeSpacing;
      const rightEyeX = 11.5 + identity.eyeSpacing;
      const eyeH = Math.max(0.8, identity.eyeSize * (1.0 - exprParams.eyeSquint * 0.45));
      for (const ex of [leftEyeX, rightEyeX]) {
        const dEye = Math.pow((fx - ex) / identity.eyeSize, 2) + Math.pow((fy - eyeY) / eyeH, 2);
        if (dEye < 1.0) {
          val -= identity.eyeDarkness * (1.0 - dEye * 0.5);
        }
      }

      // Eyebrows
      const browY = eyeY - identity.browOffset - exprParams.browLift;
      for (const ex of [leftEyeX, rightEyeX]) {
        if (Math.abs(fx - ex) < identity.eyeSize * 1.25 && Math.abs(fy - browY) < identity.browThickness) {
          val -= identity.browDarkness;
        }
      }

      // Nose bridge & tip
      if (Math.abs(fx - 11.5) < identity.noseWidth && fy >= eyeY && fy <= identity.noseTipY) {
        val += identity.noseHighlight;
      }
      if (Math.abs(fx - 11.5) < identity.noseWidth * 1.4 && Math.abs(fy - identity.noseTipY) < 0.9) {
        val -= 14;
      }

      // Mouth (expression-sensitive curve & opening)
      const mouthXNorm = (fx - 11.5) / identity.mouthWidth;
      if (Math.abs(mouthXNorm) <= 1.0) {
        const targetMouthY = identity.mouthY + exprParams.mouthCurve * (mouthXNorm * mouthXNorm);
        const mouthHalfH = 0.7 + exprParams.mouthOpen * (1.0 - mouthXNorm * mouthXNorm);
        if (Math.abs(fy - targetMouthY) <= mouthHalfH) {
          val -= exprParams.mouthOpen > 0.7 ? 75 : 42;
        }
      }

      // Apply identity texture signature & lighting gain/bias
      val += identity.textureAmp * Math.sin(fx * identity.freqX + fy * identity.freqY);
      gray[y * 24 + x] = Math.max(5, Math.min(250, val * exprParams.gain + exprParams.bias));
    }
  }

  // Z-score normalization
  let mean = 0;
  for (const v of gray) mean += v;
  mean /= gray.length;
  let varSum = 0;
  for (const v of gray) varSum += (v - mean) * (v - mean);
  const invStd = Math.sqrt(varSum / gray.length) > 1e-6 ? 1 / Math.sqrt(varSum / gray.length) : 1;
  const zGray = gray.map((v) => (v - mean) * invStd);

  // Part 1: 8x8 structure
  const features = [];
  for (let gy = 0; gy < 8; gy++) {
    for (let gx = 0; gx < 8; gx++) {
      let sum = 0;
      for (let dy = 0; dy < 3; dy++) {
        for (let dx = 0; dx < 3; dx++) {
          sum += zGray[(gy * 3 + dy) * 24 + (gx * 3 + dx)];
        }
      }
      features.push(sum / 9);
    }
  }

  // Part 2: 2x2 quadrants x 16-bin HOG
  const hog = new Array(64).fill(0);
  for (let y = 1; y < 23; y++) {
    for (let x = 1; x < 23; x++) {
      const gx = zGray[y * 24 + (x + 1)] - zGray[y * 24 + (x - 1)];
      const gy = zGray[(y + 1) * 24 + x] - zGray[(y - 1) * 24 + x];
      const mag = Math.sqrt(gx * gx + gy * gy);
      let angle = Math.atan2(gy, gx);
      if (angle < 0) angle += 2 * Math.PI;
      const bin = Math.min(15, Math.max(0, Math.floor((angle / (2 * Math.PI)) * 16)));
      const quad = (y >= 12 ? 2 : 0) + (x >= 12 ? 1 : 0);
      hog[quad * 16 + bin] += mag;
    }
  }
  const hogNorm = Math.sqrt(hog.reduce((acc, v) => acc + v * v, 0));
  const hogScale = hogNorm > 1e-9 ? 8.0 / hogNorm : 1.0;
  for (const v of hog) features.push(v * hogScale);

  const totalNorm = Math.sqrt(features.reduce((acc, v) => acc + v * v, 0));
  return features.map((v) => Number((v / totalNorm).toFixed(6)));
}

const IDENTITIES = [
  {
    name: 'Aarav Sharma',
    usn: '1CR21CS201',
    email: 'aarav.expr@contineo.edu',
    faceWidth: 8.6,
    faceHeight: 10.2,
    skinTone: 185,
    bgTone: 45,
    eyeY: 9.0,
    eyeSpacing: 3.6,
    eyeSize: 1.7,
    eyeDarkness: 85,
    browOffset: 2.1,
    browThickness: 0.7,
    browDarkness: 75,
    noseWidth: 1.1,
    noseTipY: 13.8,
    noseHighlight: 26,
    mouthY: 17.2,
    mouthWidth: 3.3,
    textureAmp: 6,
    freqX: 0.5,
    freqY: 0.3,
  },
  {
    name: 'Diya Nair',
    usn: '1CR21CS202',
    email: 'diya.expr@contineo.edu',
    faceWidth: 7.4,
    faceHeight: 9.2,
    skinTone: 205,
    bgTone: 110,
    eyeY: 9.8,
    eyeSpacing: 4.5,
    eyeSize: 2.1,
    eyeDarkness: 95,
    browOffset: 2.6,
    browThickness: 0.5,
    browDarkness: 65,
    noseWidth: 0.8,
    noseTipY: 13.0,
    noseHighlight: 32,
    mouthY: 16.5,
    mouthWidth: 2.6,
    textureAmp: 12,
    freqX: 1.1,
    freqY: 0.9,
  },
  {
    name: 'Rohan Verma',
    usn: '1CR21CS203',
    email: 'rohan.expr@contineo.edu',
    faceWidth: 9.8,
    faceHeight: 10.8,
    skinTone: 145,
    bgTone: 220,
    eyeY: 8.2,
    eyeSpacing: 3.0,
    eyeSize: 1.4,
    eyeDarkness: 70,
    browOffset: 1.8,
    browThickness: 1.1,
    browDarkness: 90,
    noseWidth: 1.6,
    noseTipY: 14.8,
    noseHighlight: 18,
    mouthY: 18.0,
    mouthWidth: 4.1,
    textureAmp: 16,
    freqX: 0.3,
    freqY: 1.3,
  },
  {
    name: 'Meera Iyer',
    usn: '1CR21CS204',
    email: 'meera.expr@contineo.edu',
    faceWidth: 8.0,
    faceHeight: 11.0,
    skinTone: 170,
    bgTone: 25,
    eyeY: 10.4,
    eyeSpacing: 4.1,
    eyeSize: 1.9,
    eyeDarkness: 88,
    browOffset: 2.9,
    browThickness: 0.6,
    browDarkness: 60,
    noseWidth: 1.0,
    noseTipY: 14.5,
    noseHighlight: 28,
    mouthY: 17.8,
    mouthWidth: 2.9,
    textureAmp: 14,
    freqX: 1.4,
    freqY: 0.4,
  },
];

const IMPOSTOR_IDENTITY = {
  name: 'Unenrolled Visitor',
  faceWidth: 6.9,
  faceHeight: 8.4,
  skinTone: 130,
  bgTone: 235,
  eyeY: 10.8,
  eyeSpacing: 5.0,
  eyeSize: 1.3,
  eyeDarkness: 98,
  browOffset: 1.5,
  browThickness: 1.2,
  browDarkness: 92,
  noseWidth: 1.8,
  noseTipY: 15.2,
  noseHighlight: 12,
  mouthY: 18.4,
  mouthWidth: 4.4,
  textureAmp: 20,
  freqX: 1.7,
  freqY: 1.5,
};

const ENROL_EXPRESSIONS = [
  'neutral',
  'smile',
  'surprised',
  'frown',
  'yaw_left',
  'yaw_right',
  'pitch_up',
  'pitch_down',
  'dim_light',
  'bright_light',
];

async function requestJson(baseUrl, path, { method = 'GET', token = null, body = null } = {}) {
  const headers = { 'Content-Type': 'application/json' };
  if (token) headers.Authorization = `Bearer ${token}`;
  const res = await fetch(`${baseUrl}${path}`, {
    method,
    headers,
    body: body !== null ? JSON.stringify(body) : undefined,
  });
  return { status: res.status, data: await res.json() };
}

test('Multi-face and multi-expression training, evaluation, and cross-app shared DB check', async (t) => {
  const app = createApp({
    nodeEnv: 'test',
    dbPath: ':memory:',
    jwtSecret: 'benchmark-jwt-secret-key-at-least-32-chars',
    faceEncryptionKey: 'benchmark-aes-key-at-least-32-chars-long',
    faceMatchThreshold: 75,
    faceDuplicateThreshold: 93,
  });

  await new Promise((resolve) => app.server.listen(0, resolve));
  const { port } = app.server.address();
  const baseUrl = `http://127.0.0.1:${port}/api/v1`;

  t.after(async () => {
    await app.close();
  });

  // 1. WP1: Enroll 4 distinct students with 10 varied facial expressions & lighting poses each
  const enrolledStudents = [];
  for (const person of IDENTITIES) {
    const faceVectors = ENROL_EXPRESSIONS.map((expr) =>
      renderFaceEmbedding(person, expr)
    );
    const reg = await requestJson(baseUrl, '/students/register', {
      method: 'POST',
      body: {
        name: person.name,
        usn: person.usn,
        email: person.email,
        password: 'Student@123',
        consent_granted: true,
        face_vectors: faceVectors,
      },
    });
    assert.equal(
      reg.status,
      201,
      `Failed registering ${person.name}: ${JSON.stringify(reg.data)}`
    );
    enrolledStudents.push({ ...reg.data.student, token: reg.data.token, identity: person });
  }

  // 2. WP1: Duplicate face rejection even with an unseen expression ('laugh')
  const laughProbeOfAarav = renderFaceEmbedding(IDENTITIES[0], 'laugh');
  const dupLaughCheck = await requestJson(baseUrl, '/students/check-duplicate', {
    method: 'POST',
    body: {
      usn: '1CR21CS999',
      email: 'new.email@contineo.edu',
      face_vectors: [laughProbeOfAarav],
    },
  });
  assert.equal(dupLaughCheck.status, 200);
  assert.equal(dupLaughCheck.data.is_duplicate, true);
  assert.equal(dupLaughCheck.data.duplicate_face, true);

  // 3. WP2: Faculty registers/logs in, reads all 4 WP1 students, creates class
  const facLogin = await requestJson(baseUrl, '/auth/faculty/register', {
    method: 'POST',
    body: {
      name: 'Dr. Benchmark Faculty',
      email: 'bench.faculty@contineo.edu',
      password: 'Password@123',
    },
  });
  assert.equal(facLogin.status, 201);
  const facultyToken = facLogin.data.token;

  const wp2Students = await requestJson(baseUrl, '/students', { token: facultyToken });
  assert.equal(wp2Students.status, 200);
  assert.equal(wp2Students.data.students.length, 4);

  const clsRes = await requestJson(baseUrl, '/classes', {
    method: 'POST',
    token: facultyToken,
    body: {
      class_code: 'CS701-EXPR',
      class_name: 'Computer Vision & AI',
      semester: 'Sem 7',
      student_ids: enrolledStudents.map((s) => s.student_id),
    },
  });
  assert.equal(clsRes.status, 201);
  const classId = clsRes.data.class.class_id;

  // 4. WP2: Classroom multi-expression matching
  // Classroom photo contains:
  // - Student 0 (Aarav) with unseen 'laugh' expression (twice across 2 photos)
  // - Student 1 (Diya) with 'smile' expression
  // - Student 2 (Rohan) with 'dim_light' expression
  // - Unenrolled impostor face
  // Student 3 (Meera) is NOT present -> should be marked Absent!
  const probeVectors = [
    renderFaceEmbedding(IDENTITIES[0], 'laugh'),
    renderFaceEmbedding(IDENTITIES[0], 'smile'),
    renderFaceEmbedding(IDENTITIES[1], 'laugh'),
    renderFaceEmbedding(IDENTITIES[2], 'dim_light'),
    renderFaceEmbedding(IMPOSTOR_IDENTITY, 'neutral'),
  ];

  const matchRes = await requestJson(baseUrl, '/attendance/match-face', {
    method: 'POST',
    token: facultyToken,
    body: { class_id: classId, probe_vectors: probeVectors },
  });
  assert.equal(matchRes.status, 200);
  assert.equal(matchRes.data.matched.length, 3);
  assert.equal(matchRes.data.duplicate_detections.length, 1);
  assert.equal(matchRes.data.unmatched_probes.length, 1);

  const matchedUsns = new Set(matchRes.data.matched.map((m) => m.usn));
  assert.deepEqual(
    matchedUsns,
    new Set(['1CR21CS201', '1CR21CS202', '1CR21CS203'])
  );

  // 5. WP2: Generate & save attendance in shared DB
  const genRes = await requestJson(baseUrl, '/attendance/generate', {
    method: 'POST',
    token: facultyToken,
    body: {
      class_id: classId,
      probe_vectors: probeVectors,
    },
  });
  assert.equal(genRes.status, 201);
  assert.equal(genRes.data.summary.total_students, 4);
  assert.equal(genRes.data.summary.present_count, 3);
  assert.equal(genRes.data.summary.absent_count, 1);

  const meeraRow = genRes.data.records.find((r) => r.usn === '1CR21CS204');
  assert.equal(meeraRow.attendance_status, 'Absent');

  // 6. Cross-check DB consistency across WP1 and WP2
  const wp2ClassAttendance = await requestJson(
    baseUrl,
    `/attendance/class/${classId}`,
    { token: facultyToken }
  );
  assert.equal(wp2ClassAttendance.status, 200);
  assert.equal(wp2ClassAttendance.data.records.length, 4);

  for (const enrolled of enrolledStudents) {
    const wp1Att = await requestJson(
      baseUrl,
      `/attendance/student/${enrolled.student_id}`,
      { token: enrolled.token }
    );
    assert.equal(wp1Att.status, 200);
    assert.equal(wp1Att.data.records.length, 1);
    const expectedStatus = enrolled.usn === '1CR21CS204' ? 'Absent' : 'Present';
    assert.equal(wp1Att.data.records[0].attendance_status, expectedStatus);
  }
});
