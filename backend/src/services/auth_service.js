import crypto from 'node:crypto';
import {
  ConflictError,
  ForbiddenError,
  UnauthorizedError,
  ValidationError,
} from '../utils/errors.js';
import {
  hashPassword,
  signToken,
  verifyPassword,
  verifyToken,
} from '../utils/crypto.js';
import {
  requireNonEmptyString,
  validateEmail,
  validatePassword,
  validateUsn,
} from '../utils/validators.js';

const ALLOWED_FACULTY_ROLES = new Set(['FACULTY', 'HOD', 'ADMIN']);

export class AuthService {
  constructor(facultyRepo, studentRepo, config) {
    this.facultyRepo = facultyRepo;
    this.studentRepo = studentRepo;
    this.config = config;
  }

  registerFaculty(payload) {
    const name = requireNonEmptyString(payload?.name, 'name', { min: 2, max: 120 });
    const email = validateEmail(payload?.email);
    const password = validatePassword(payload?.password);
    const role = (payload?.role ? String(payload.role).trim().toUpperCase() : 'FACULTY');
    const department = payload?.department
      ? requireNonEmptyString(payload.department, 'department', { min: 2, max: 100 })
      : null;

    if (!ALLOWED_FACULTY_ROLES.has(role)) {
      throw new ValidationError('role must be one of FACULTY, HOD, or ADMIN');
    }

    const existing = this.facultyRepo.findByEmailForAuth(email);
    if (existing) {
      throw new ConflictError('A faculty account with this email already exists');
    }

    const now = new Date().toISOString();
    const faculty = this.facultyRepo.create({
      faculty_id: crypto.randomUUID(),
      name,
      email,
      password_hash: hashPassword(password),
      role,
      department,
      is_active: true,
      created_at: now,
      updated_at: now,
    });

    const token = signToken(
      {
        sub: faculty.faculty_id,
        email: faculty.email,
        name: faculty.name,
        role: faculty.role,
        app: 'WP2',
      },
      this.config.jwtSecret,
      this.config.tokenTtlSeconds
    );

    return { faculty, token };
  }

  loginFaculty(payload) {
    const email = validateEmail(payload?.email);
    const password = requireNonEmptyString(payload?.password, 'password', {
      min: 1,
      max: 128,
    });

    const faculty = this.facultyRepo.findByEmailForAuth(email);
    if (!faculty || !verifyPassword(password, faculty.password_hash)) {
      throw new UnauthorizedError('Invalid faculty email or password');
    }
    if (!faculty.is_active) {
      throw new ForbiddenError('Faculty account is inactive');
    }

    const token = signToken(
      {
        sub: faculty.faculty_id,
        email: faculty.email,
        name: faculty.name,
        role: faculty.role,
        app: 'WP2',
      },
      this.config.jwtSecret,
      this.config.tokenTtlSeconds
    );

    const { password_hash: _omitted, ...publicFaculty } = faculty;
    return { faculty: publicFaculty, token };
  }

  loginStudent(payload) {
    const email = validateEmail(payload?.email);
    const password = requireNonEmptyString(payload?.password, 'password', {
      min: 1,
      max: 128,
    });

    const student = this.studentRepo.findByEmailForAuth(email);
    if (!student) {
      throw new UnauthorizedError(
        'Student account not found. Please register as a new student.'
      );
    }
    if (!verifyPassword(password, student.password_hash)) {
      throw new UnauthorizedError('Invalid student email or password');
    }

    const token = signToken(
      {
        sub: student.student_id,
        email: student.email,
        usn: student.usn,
        name: student.name,
        role: 'STUDENT',
        app: 'WP1',
      },
      this.config.jwtSecret,
      this.config.tokenTtlSeconds
    );

    const hasFace = student.face_vector_dim > 0;
    const consentGranted = Boolean(student.consent_granted);
    const { password_hash: _omitted, ...publicStudent } = student;

    return {
      student: {
        ...publicStudent,
        consent_granted: consentGranted,
        has_face_data: hasFace,
        registration_status: hasFace && consentGranted ? 'REGISTERED' : 'PENDING',
      },
      token,
    };
  }

  authenticateHeader(authHeader) {
    if (!authHeader || typeof authHeader !== 'string') {
      throw new UnauthorizedError('Authorization header is required');
    }
    const [scheme, token] = authHeader.split(' ');
    if (scheme !== 'Bearer' || !token) {
      throw new UnauthorizedError('Authorization header must use Bearer <token>');
    }
    return verifyToken(token, this.config.jwtSecret);
  }
}
