import {
  FACULTY_ROLES,
  requireAuth,
  requireRoles,
  requireSelfOrFaculty,
} from '../middleware/auth_middleware.js';
import { NotFoundError, ValidationError } from '../utils/errors.js';

function sendJson(res, statusCode, payload) {
  const body = JSON.stringify(payload);
  res.writeHead(statusCode, {
    'Content-Type': 'application/json; charset=utf-8',
    'Content-Length': Buffer.byteLength(body),
  });
  res.end(body);
}

async function readJsonBody(req, maxBytes) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    let totalBytes = 0;

    req.on('data', (chunk) => {
      totalBytes += chunk.length;
      if (totalBytes > maxBytes) {
        req.destroy();
        const err = new ValidationError('Request payload too large');
        err.statusCode = 413;
        err.code = 'PAYLOAD_TOO_LARGE';
        reject(err);
        return;
      }
      chunks.push(chunk);
    });

    req.on('end', () => {
      if (chunks.length === 0) {
        resolve({});
        return;
      }
      const raw = Buffer.concat(chunks).toString('utf8').trim();
      if (!raw) {
        resolve({});
        return;
      }
      try {
        const parsed = JSON.parse(raw);
        if (parsed === null || typeof parsed !== 'object' || Array.isArray(parsed)) {
          reject(new ValidationError('JSON body must be an object'));
          return;
        }
        resolve(parsed);
      } catch {
        reject(new ValidationError('Invalid JSON request body'));
      }
    });

    req.on('error', (err) => reject(err));
  });
}

export function createApiHandler({
  db,
  config,
  authService,
  studentService,
  classService,
  attendanceService,
}) {
  return async function handleRequest(req, res) {
    res.setHeader('Access-Control-Allow-Origin', '*');
    res.setHeader(
      'Access-Control-Allow-Methods',
      'GET, POST, PUT, DELETE, OPTIONS'
    );
    res.setHeader(
      'Access-Control-Allow-Headers',
      'Content-Type, Authorization'
    );

    if (req.method === 'OPTIONS') {
      res.writeHead(204);
      res.end();
      return;
    }

    const url = new URL(req.url || '/', `http://${req.headers.host || 'localhost'}`);
    const pathname = url.pathname.replace(/\/+$/, '') || '/';
    const method = req.method || 'GET';

    // Health check
    if (method === 'GET' && pathname === '/api/v1/health') {
      const row = db.prepare('SELECT 1 AS ok').get();
      sendJson(res, 200, {
        status: 'ok',
        database: row?.ok === 1 ? 'connected' : 'error',
        timestamp: new Date().toISOString(),
      });
      return;
    }

    // Auth routes
    if (method === 'POST' && pathname === '/api/v1/auth/faculty/register') {
      const body = await readJsonBody(req, config.maxBodyBytes);
      const result = authService.registerFaculty(body);
      sendJson(res, 201, result);
      return;
    }

    if (method === 'POST' && pathname === '/api/v1/auth/faculty/login') {
      const body = await readJsonBody(req, config.maxBodyBytes);
      const result = authService.loginFaculty(body);
      sendJson(res, 200, result);
      return;
    }

    if (method === 'POST' && pathname === '/api/v1/auth/student/login') {
      const body = await readJsonBody(req, config.maxBodyBytes);
      const result = authService.loginStudent(body);
      sendJson(res, 200, result);
      return;
    }

    if (method === 'GET' && pathname === '/api/v1/auth/me') {
      const user = requireAuth(authService, req);
      sendJson(res, 200, { user });
      return;
    }

    // Student registration & profile routes (WP1 & WP2)
    if (method === 'POST' && pathname === '/api/v1/students/check-duplicate') {
      const body = await readJsonBody(req, config.maxBodyBytes);
      const result = studentService.checkDuplicate(body);
      sendJson(res, 200, result);
      return;
    }

    if (method === 'POST' && pathname === '/api/v1/students/register') {
      const body = await readJsonBody(req, config.maxBodyBytes);
      const result = studentService.registerStudent(body);
      sendJson(res, 201, result);
      return;
    }

    if (method === 'GET' && pathname === '/api/v1/students') {
      requireRoles(authService, req, FACULTY_ROLES);
      const students = studentService.listStudents();
      sendJson(res, 200, { students });
      return;
    }

    const studentFaceMatch = pathname.match(
      /^\/api\/v1\/students\/([^/]+)\/face-vectors$/
    );
    if (method === 'PUT' && studentFaceMatch) {
      const studentId = decodeURIComponent(studentFaceMatch[1]);
      requireSelfOrFaculty(authService, req, studentId);
      const body = await readJsonBody(req, config.maxBodyBytes);
      const student = studentService.updateFaceVectors(studentId, body);
      sendJson(res, 200, { student });
      return;
    }

    const studentByIdMatch = pathname.match(/^\/api\/v1\/students\/([^/]+)$/);
    if (method === 'GET' && studentByIdMatch) {
      const studentId = decodeURIComponent(studentByIdMatch[1]);
      requireSelfOrFaculty(authService, req, studentId);
      const student = studentService.getStudentById(studentId);
      sendJson(res, 200, { student });
      return;
    }

    // Class management routes (WP2)
    if (method === 'POST' && pathname === '/api/v1/classes') {
      const user = requireRoles(authService, req, FACULTY_ROLES);
      const body = await readJsonBody(req, config.maxBodyBytes);
      const cls = classService.createClass(body, user.sub);
      sendJson(res, 201, { class: cls });
      return;
    }

    if (method === 'GET' && pathname === '/api/v1/classes') {
      requireRoles(authService, req, FACULTY_ROLES);
      const facultyId = url.searchParams.get('faculty_id');
      const classes = classService.listClasses({ facultyId });
      sendJson(res, 200, { classes });
      return;
    }

    const classStudentsMatch = pathname.match(
      /^\/api\/v1\/classes\/([^/]+)\/students$/
    );
    if (method === 'POST' && classStudentsMatch) {
      requireRoles(authService, req, FACULTY_ROLES);
      const classId = decodeURIComponent(classStudentsMatch[1]);
      const body = await readJsonBody(req, config.maxBodyBytes);
      const cls = classService.addStudentsToClass(classId, body);
      sendJson(res, 200, { class: cls });
      return;
    }

    const removeClassStudentMatch = pathname.match(
      /^\/api\/v1\/classes\/([^/]+)\/students\/([^/]+)$/
    );
    if (method === 'DELETE' && removeClassStudentMatch) {
      requireRoles(authService, req, FACULTY_ROLES);
      const classId = decodeURIComponent(removeClassStudentMatch[1]);
      const studentId = decodeURIComponent(removeClassStudentMatch[2]);
      const cls = classService.removeStudentFromClass(classId, studentId);
      sendJson(res, 200, { class: cls });
      return;
    }

    const classByIdMatch = pathname.match(/^\/api\/v1\/classes\/([^/]+)$/);
    if (method === 'GET' && classByIdMatch) {
      requireRoles(authService, req, FACULTY_ROLES);
      const classId = decodeURIComponent(classByIdMatch[1]);
      const cls = classService.getClassById(classId);
      sendJson(res, 200, { class: cls });
      return;
    }

    // Face matching & attendance generation routes (WP2 + WP1 student history)
    if (method === 'POST' && pathname === '/api/v1/attendance/match-face') {
      requireRoles(authService, req, FACULTY_ROLES);
      const body = await readJsonBody(req, config.maxBodyBytes);
      const result = attendanceService.matchFaces(body);
      sendJson(res, 200, result);
      return;
    }

    if (method === 'POST' && pathname === '/api/v1/attendance/generate') {
      const user = requireRoles(authService, req, FACULTY_ROLES);
      const body = await readJsonBody(req, config.maxBodyBytes);
      const result = attendanceService.generateAttendance(body, user.sub);
      sendJson(res, 201, result);
      return;
    }

    const attendanceClassMatch = pathname.match(
      /^\/api\/v1\/attendance\/class\/([^/]+)$/
    );
    if (method === 'GET' && attendanceClassMatch) {
      requireRoles(authService, req, FACULTY_ROLES);
      const classId = decodeURIComponent(attendanceClassMatch[1]);
      const date = url.searchParams.get('date');
      const sessionId = url.searchParams.get('session_id');
      const result = attendanceService.getClassAttendance(classId, {
        date,
        sessionId,
      });
      sendJson(res, 200, result);
      return;
    }

    const attendanceStudentMatch = pathname.match(
      /^\/api\/v1\/attendance\/student\/([^/]+)$/
    );
    if (method === 'GET' && attendanceStudentMatch) {
      const studentId = decodeURIComponent(attendanceStudentMatch[1]);
      requireSelfOrFaculty(authService, req, studentId);
      const result = attendanceService.getStudentAttendance(studentId);
      sendJson(res, 200, result);
      return;
    }

    throw new NotFoundError(`Route not found: ${method} ${pathname}`);
  };
}
