import http from 'node:http';
import { loadConfig } from './config/env.js';
import { initDatabase } from './db/database.js';
import { StudentRepository } from './repositories/student_repository.js';
import { FacultyRepository } from './repositories/faculty_repository.js';
import { ClassRepository } from './repositories/class_repository.js';
import { AttendanceRepository } from './repositories/attendance_repository.js';
import { AuthService } from './services/auth_service.js';
import { StudentService } from './services/student_service.js';
import { ClassService } from './services/class_service.js';
import { AttendanceService } from './services/attendance_service.js';
import { createApiHandler } from './routes/api_router.js';
import { AppError } from './utils/errors.js';

export function createApp(configOverrides = {}) {
  const config = loadConfig(configOverrides);
  const db = initDatabase(config);

  const studentRepo = new StudentRepository(db);
  const facultyRepo = new FacultyRepository(db);
  const classRepo = new ClassRepository(db);
  const attendanceRepo = new AttendanceRepository(db);

  const authService = new AuthService(facultyRepo, studentRepo, config);
  const studentService = new StudentService(studentRepo, config);
  const classService = new ClassService(classRepo, studentRepo, facultyRepo);
  const attendanceService = new AttendanceService(
    attendanceRepo,
    classRepo,
    studentRepo,
    config
  );

  const handler = createApiHandler({
    db,
    config,
    authService,
    studentService,
    classService,
    attendanceService,
  });

  const server = http.createServer(async (req, res) => {
    try {
      await handler(req, res);
    } catch (err) {
      let statusCode = 500;
      let code = 'INTERNAL_ERROR';
      let message = 'An unexpected server error occurred';
      let details = null;

      if (err instanceof AppError) {
        statusCode = err.statusCode;
        code = err.code;
        message = err.message;
        details = err.details;
      } else if (
        err?.message &&
        String(err.message).includes('UNIQUE constraint failed')
      ) {
        statusCode = 409;
        code = 'CONFLICT';
        message = 'Duplicate record violates database uniqueness constraint';
      } else if (
        err?.message &&
        String(err.message).includes('FOREIGN KEY constraint failed')
      ) {
        statusCode = 400;
        code = 'FOREIGN_KEY_ERROR';
        message = 'Referenced entity does not exist';
      }

      if (statusCode >= 500 && config.nodeEnv !== 'test') {
        console.error('[ServerError]', err?.message || err);
      }

      if (!res.headersSent) {
        const body = JSON.stringify({
          error: {
            code,
            message,
            ...(details ? { details } : {}),
          },
        });
        res.writeHead(statusCode, {
          'Content-Type': 'application/json; charset=utf-8',
          'Content-Length': Buffer.byteLength(body),
        });
        res.end(body);
      }
    }
  });

  return {
    server,
    db,
    config,
    services: { authService, studentService, classService, attendanceService },
    close() {
      return new Promise((resolve) => {
        server.close(() => {
          try {
            db.close();
          } catch {
            // Ignore already-closed DB
          }
          resolve();
        });
      });
    },
  };
}
