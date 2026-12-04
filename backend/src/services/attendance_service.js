import crypto from 'node:crypto';
import {
  ConflictError,
  NotFoundError,
  ValidationError,
} from '../utils/errors.js';
import { decryptFaceVector } from '../utils/crypto.js';
import { matchClassroomProbes } from '../utils/face_matching.js';
import { requireNonEmptyString } from '../utils/validators.js';

export class AttendanceService {
  constructor(attendanceRepo, classRepo, studentRepo, config) {
    this.attendanceRepo = attendanceRepo;
    this.classRepo = classRepo;
    this.studentRepo = studentRepo;
    this.config = config;
  }

  _loadEnrolledDecryptedStudents(classId) {
    const cls = this.classRepo.findByIdWithRoster(classId);
    if (!cls) {
      throw new NotFoundError('Class not found');
    }
    if (cls.student_list.length === 0) {
      throw new ValidationError(
        'Cannot match faces or generate attendance for a class with no enrolled students'
      );
    }

    const rows = this.studentRepo.findEnrolledWithEncryptedFaces(classId);
    const decrypted = rows.map((row) => ({
      student_id: row.student_id,
      name: row.name,
      usn: row.usn,
      email: row.email,
      faceVectors: decryptFaceVector(
        row.face_vector_encrypted,
        this.config.faceEncryptionKey
      ),
    }));

    return { cls, enrolledWithFaces: decrypted };
  }

  matchFaces(payload) {
    const classId = requireNonEmptyString(payload?.class_id, 'class_id', {
      min: 4,
      max: 64,
    });

    const probeVectors = this._extractProbeVectors(payload);
    const threshold =
      payload?.threshold !== undefined
        ? this._validatePercentage(payload.threshold, 'threshold')
        : this.config.faceMatchThreshold;

    const { cls, enrolledWithFaces } =
      this._loadEnrolledDecryptedStudents(classId);

    const matchingResult = matchClassroomProbes(
      probeVectors,
      enrolledWithFaces,
      threshold
    );

    const matchedMap = new Map(
      matchingResult.matched.map((m) => [m.student_id, m.match_percentage])
    );

    const attendancePreview = cls.student_list.map((student) => {
      const present = matchedMap.has(student.student_id);
      return {
        student_id: student.student_id,
        name: student.name,
        usn: student.usn,
        match_percentage: present ? matchedMap.get(student.student_id) : 0,
        attendance_status: present ? 'Present' : 'Absent',
      };
    });

    return {
      class_id: cls.class_id,
      class_code: cls.class_code,
      class_name: cls.class_name,
      enrolled_count: cls.student_list.length,
      ...matchingResult,
      attendance_preview: attendancePreview,
    };
  }

  generateAttendance(payload, facultyId) {
    const classId = requireNonEmptyString(payload?.class_id, 'class_id', {
      min: 4,
      max: 64,
    });
    const cls = this.classRepo.findByIdWithRoster(classId);
    if (!cls) {
      throw new NotFoundError('Class not found');
    }
    if (cls.student_list.length === 0) {
      throw new ValidationError(
        'Cannot generate attendance for a class with no enrolled students'
      );
    }

    const recordedAt =
      typeof payload?.recorded_at === 'string' &&
      !Number.isNaN(Date.parse(payload.recorded_at))
        ? new Date(payload.recorded_at).toISOString()
        : new Date().toISOString();

    const attendanceDate = recordedAt.slice(0, 10);
    if (this.attendanceRepo.existsForClassOnDate(cls.class_id, attendanceDate)) {
      throw new ConflictError(
        `Attendance has already been saved for ${cls.class_code} on ${attendanceDate}`,
        { class_id: cls.class_id, date: attendanceDate }
      );
    }

    const enrolledMap = new Map(
      cls.student_list.map((s) => [s.student_id, s])
    );

    // Map<student_id, match_percentage>
    const presentMatches = new Map();
    let matchingSummary = null;

    if (payload?.probe_vectors !== undefined || payload?.probe_vector !== undefined) {
      const probeVectors = this._extractProbeVectors(payload);
      const threshold =
        payload?.threshold !== undefined
          ? this._validatePercentage(payload.threshold, 'threshold')
          : this.config.faceMatchThreshold;

      const { enrolledWithFaces } =
        this._loadEnrolledDecryptedStudents(classId);
      matchingSummary = matchClassroomProbes(
        probeVectors,
        enrolledWithFaces,
        threshold
      );
      for (const m of matchingSummary.matched) {
        presentMatches.set(m.student_id, m.match_percentage);
      }
    } else if (Array.isArray(payload?.matches)) {
      for (const item of payload.matches) {
        const sId = requireNonEmptyString(item?.student_id, 'matches[].student_id', {
          min: 4,
          max: 64,
        });
        if (!enrolledMap.has(sId)) {
          throw new ValidationError(
            `Student ${sId} is not enrolled in class ${cls.class_code}`
          );
        }
        const pct = this._validatePercentage(
          item?.match_percentage ?? 100,
          'matches[].match_percentage'
        );
        presentMatches.set(sId, pct);
      }
    } else {
      throw new ValidationError(
        'Provide either probe_vectors / probe_vector or matches array to generate attendance'
      );
    }

    const sessionId = payload?.session_id
      ? requireNonEmptyString(payload.session_id, 'session_id', { min: 4, max: 64 })
      : `SES-${crypto.randomUUID()}`;

    const recordsToCreate = cls.student_list.map((student) => {
      const isPresent = presentMatches.has(student.student_id);
      return {
        attendance_id: crypto.randomUUID(),
        session_id: sessionId,
        class_id: cls.class_id,
        student_id: student.student_id,
        usn: student.usn,
        match_percentage: isPresent ? presentMatches.get(student.student_id) : 0,
        attendance_status: isPresent ? 'Present' : 'Absent',
        recorded_at: recordedAt,
        recorded_by_faculty_id: facultyId,
      };
    });

    const savedRecords = this.attendanceRepo.createBatch(recordsToCreate);
    const presentCount = savedRecords.filter(
      (r) => r.attendance_status === 'Present'
    ).length;

    return {
      session_id: sessionId,
      class_id: cls.class_id,
      class_code: cls.class_code,
      class_name: cls.class_name,
      recorded_at: recordedAt,
      summary: {
        total_students: savedRecords.length,
        present_count: presentCount,
        absent_count: savedRecords.length - presentCount,
      },
      matching_summary: matchingSummary,
      records: savedRecords,
    };
  }

  getClassAttendance(classId, filters = {}) {
    const id = requireNonEmptyString(classId, 'class_id', { min: 4, max: 64 });
    const cls = this.classRepo.findRawById(id);
    if (!cls) {
      throw new NotFoundError('Class not found');
    }
    return {
      class_id: cls.class_id,
      class_code: cls.class_code,
      class_name: cls.class_name,
      records: this.attendanceRepo.findByClass(id, filters),
    };
  }

  getStudentAttendance(studentId) {
    const id = requireNonEmptyString(studentId, 'student_id', { min: 4, max: 64 });
    const student = this.studentRepo.findPublicById(id);
    if (!student) {
      throw new NotFoundError('Student not found');
    }
    return {
      student_id: student.student_id,
      name: student.name,
      usn: student.usn,
      records: this.attendanceRepo.findByStudent(id),
    };
  }

  _extractProbeVectors(payload) {
    if (Array.isArray(payload?.probe_vectors)) {
      if (payload.probe_vectors.length === 0) {
        throw new ValidationError('probe_vectors must not be empty');
      }
      return payload.probe_vectors;
    }
    if (Array.isArray(payload?.probe_vector)) {
      return [payload.probe_vector];
    }
    throw new ValidationError('probe_vectors (or probe_vector) is required');
  }

  _validatePercentage(val, fieldName) {
    const num = Number(val);
    if (!Number.isFinite(num) || num < 0 || num > 100) {
      throw new ValidationError(`${fieldName} must be a number between 0 and 100`);
    }
    return Number(num.toFixed(2));
  }
}
