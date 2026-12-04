import crypto from 'node:crypto';
import {
  ConflictError,
  NotFoundError,
  ValidationError,
} from '../utils/errors.js';
import { requireNonEmptyString, validateUsn } from '../utils/validators.js';

export class ClassService {
  constructor(classRepo, studentRepo, facultyRepo) {
    this.classRepo = classRepo;
    this.studentRepo = studentRepo;
    this.facultyRepo = facultyRepo;
  }

  _resolveStudentIds(payload) {
    const resolvedIds = new Set();

    if (payload?.student_ids !== undefined) {
      if (!Array.isArray(payload.student_ids)) {
        throw new ValidationError('student_ids must be an array');
      }
      const ids = payload.student_ids.map((id) =>
        requireNonEmptyString(id, 'student_ids[]', { min: 4, max: 64 })
      );
      if (ids.length > 0) {
        const found = this.studentRepo.findByIds(ids);
        const foundSet = new Set(found.map((s) => s.student_id));
        const missing = ids.filter((id) => !foundSet.has(id));
        if (missing.length > 0) {
          throw new NotFoundError(
            `Unknown student_id(s): ${missing.join(', ')}`
          );
        }
        ids.forEach((id) => resolvedIds.add(id));
      }
    }

    if (payload?.student_usns !== undefined) {
      if (!Array.isArray(payload.student_usns)) {
        throw new ValidationError('student_usns must be an array');
      }
      const usns = payload.student_usns.map((u) => validateUsn(u));
      if (usns.length > 0) {
        const found = this.studentRepo.findByUsns(usns);
        const foundSet = new Set(found.map((s) => s.usn.toUpperCase()));
        const missing = usns.filter((u) => !foundSet.has(u));
        if (missing.length > 0) {
          throw new NotFoundError(
            `Unknown student USN(s): ${missing.join(', ')}`
          );
        }
        found.forEach((s) => resolvedIds.add(s.student_id));
      }
    }

    return [...resolvedIds];
  }

  createClass(payload, authenticatedFacultyId) {
    const className = requireNonEmptyString(payload?.class_name, 'class_name', {
      min: 2,
      max: 150,
    });
    const classCode = requireNonEmptyString(payload?.class_code, 'class_code', {
      min: 2,
      max: 32,
    }).toUpperCase();

    const facultyId = payload?.faculty_id
      ? requireNonEmptyString(payload.faculty_id, 'faculty_id', {
          min: 4,
          max: 64,
        })
      : authenticatedFacultyId;

    const faculty = this.facultyRepo.findPublicById(facultyId);
    if (!faculty) {
      throw new NotFoundError('Assigned faculty account not found');
    }

    const existing = this.classRepo.findByCode(classCode);
    if (existing) {
      throw new ConflictError('A class with this class_code already exists');
    }

    const semester = payload?.semester
      ? requireNonEmptyString(payload.semester, 'semester', { min: 1, max: 32 })
      : null;

    const studentIds = this._resolveStudentIds(payload);
    const now = new Date().toISOString();

    return this.classRepo.create(
      {
        class_id: crypto.randomUUID(),
        class_code: classCode,
        class_name: className,
        faculty_id: facultyId,
        semester,
        created_at: now,
        updated_at: now,
      },
      studentIds
    );
  }

  listClasses({ facultyId = null } = {}) {
    return this.classRepo.listAll({ facultyId });
  }

  getClassById(classId) {
    const id = requireNonEmptyString(classId, 'class_id', { min: 4, max: 64 });
    const cls = this.classRepo.findByIdWithRoster(id);
    if (!cls) {
      throw new NotFoundError('Class not found');
    }
    return cls;
  }

  addStudentsToClass(classId, payload) {
    const id = requireNonEmptyString(classId, 'class_id', { min: 4, max: 64 });
    const existing = this.classRepo.findRawById(id);
    if (!existing) {
      throw new NotFoundError('Class not found');
    }

    const studentIds = this._resolveStudentIds(payload);
    if (studentIds.length === 0) {
      throw new ValidationError(
        'Provide at least one student_ids or student_usns entry'
      );
    }

    return this.classRepo.addStudents(id, studentIds, new Date().toISOString());
  }

  removeStudentFromClass(classId, studentId) {
    const cId = requireNonEmptyString(classId, 'class_id', { min: 4, max: 64 });
    const sId = requireNonEmptyString(studentId, 'student_id', { min: 4, max: 64 });
    const removed = this.classRepo.removeStudent(
      cId,
      sId,
      new Date().toISOString()
    );
    if (!removed) {
      throw new NotFoundError('Student enrollment not found in this class');
    }
    return this.classRepo.findByIdWithRoster(cId);
  }
}
