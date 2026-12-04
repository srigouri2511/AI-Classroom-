import crypto from 'node:crypto';
import {
  ConflictError,
  NotFoundError,
  ValidationError,
} from '../utils/errors.js';
import {
  decryptFaceVector,
  encryptFaceVector,
  hashPassword,
  signToken,
} from '../utils/crypto.js';
import {
  cosineSimilarity,
  scoreProbeAgainstStudent,
} from '../utils/face_matching.js';
import {
  normalizeFaceVectorList,
  requireNonEmptyString,
  validateEmail,
  validatePassword,
  validateUsn,
} from '../utils/validators.js';

export class StudentService {
  constructor(studentRepo, config) {
    this.studentRepo = studentRepo;
    this.config = config;
  }

  _findFaceDuplicate(normalizedVectors, excludeStudentId = null) {
    const existingRows = this.studentRepo.findAllWithEncryptedFaces();
    let bestMatch = null;

    for (const row of existingRows) {
      if (excludeStudentId && row.student_id === excludeStudentId) continue;
      let storedVectors;
      try {
        storedVectors = decryptFaceVector(
          row.face_vector_encrypted,
          this.config.faceEncryptionKey
        );
      } catch {
        continue;
      }
      if (!Array.isArray(storedVectors) || storedVectors.length === 0) continue;

      let studentBestPct = 0;
      for (const probe of normalizedVectors) {
        const { match_percentage } = scoreProbeAgainstStudent(
          probe,
          storedVectors
        );
        if (match_percentage > studentBestPct) {
          studentBestPct = match_percentage;
        }
      }

      if (
        studentBestPct >= this.config.faceDuplicateThreshold &&
        (!bestMatch || studentBestPct > bestMatch.match_percentage)
      ) {
        bestMatch = {
          student_id: row.student_id,
          usn: row.usn,
          match_percentage: studentBestPct,
        };
      }
    }

    return bestMatch;
  }

  checkDuplicate(payload) {
    const usn = payload?.usn ? validateUsn(payload.usn) : null;
    const email = payload?.email ? validateEmail(payload.email) : null;

    if (!usn && !email && payload?.face_vectors === undefined) {
      throw new ValidationError(
        'Provide at least one of usn, email, or face_vectors to check for duplicates'
      );
    }

    const existingUsn = usn ? this.studentRepo.findPublicByUsn(usn) : null;
    const existingEmail = email ? this.studentRepo.findPublicByEmail(email) : null;

    let faceMatch = null;
    if (payload?.face_vectors !== undefined) {
      const { vectors } = normalizeFaceVectorList(payload.face_vectors);
      faceMatch = this._findFaceDuplicate(vectors);
    }

    const reasons = [];
    if (existingUsn) reasons.push('USN is already registered');
    if (existingEmail) reasons.push('Email is already registered');
    if (faceMatch) {
      reasons.push(
        `Matching face record already exists (${faceMatch.match_percentage}% similarity)`
      );
    }

    return {
      is_duplicate: reasons.length > 0,
      duplicate_usn: Boolean(existingUsn),
      duplicate_email: Boolean(existingEmail),
      duplicate_face: Boolean(faceMatch),
      face_match_percentage: faceMatch?.match_percentage ?? null,
      reasons,
    };
  }

  registerStudent(payload) {
    const name = requireNonEmptyString(payload?.name, 'name', { min: 2, max: 120 });
    const usn = validateUsn(payload?.usn);
    const email = validateEmail(payload?.email);
    const password = validatePassword(payload?.password);

    if (payload?.consent_granted !== true) {
      throw new ValidationError(
        'Explicit facial data consent (consent_granted: true) is required before registration'
      );
    }

    const existing = this.studentRepo.findByUsnOrEmail(usn, email);
    if (existing) {
      const conflictField =
        existing.usn.toUpperCase() === usn ? 'USN' : 'email';
      throw new ConflictError(
        `Student already registered with this ${conflictField}`,
        { field: conflictField.toLowerCase() }
      );
    }

    const { vectors, dimension } = normalizeFaceVectorList(payload?.face_vectors);
    // Ensure all uploaded photos belong to the same student (self-consistency check)
    if (vectors.length > 1) {
      const anchor = vectors[0];
      for (let i = 1; i < vectors.length; i++) {
        if (cosineSimilarity(anchor, vectors[i]) < 0.65) {
          throw new ValidationError(
            'All uploaded photos must show the same student face. Please retake inconsistent photos.'
          );
        }
      }
    }

    const faceDuplicate = this._findFaceDuplicate(vectors);
    if (faceDuplicate) {
      throw new ConflictError(
        'A student with matching facial data is already registered',
        {
          field: 'face_vectors',
          match_percentage: faceDuplicate.match_percentage,
        }
      );
    }

    const encryptedVectors = encryptFaceVector(
      vectors,
      this.config.faceEncryptionKey
    );

    const now = new Date().toISOString();
    const consentTimestamp =
      typeof payload?.consent_timestamp === 'string' &&
      !Number.isNaN(Date.parse(payload.consent_timestamp))
        ? new Date(payload.consent_timestamp).toISOString()
        : now;

    const modelVersion = payload?.face_model_version
      ? requireNonEmptyString(payload.face_model_version, 'face_model_version', {
          min: 2,
          max: 64,
        })
      : 'contineo-embed-v1';

    const student = this.studentRepo.create({
      student_id: crypto.randomUUID(),
      name,
      usn,
      email,
      password_hash: hashPassword(password),
      registration_date: now,
      consent_granted: true,
      consent_timestamp: consentTimestamp,
      face_vector_encrypted: encryptedVectors,
      face_vector_dim: dimension,
      face_model_version: modelVersion,
      created_at: now,
      updated_at: now,
    });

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

    return {
      student: {
        ...student,
        consent_granted: Boolean(student.consent_granted),
        has_face_data: true,
        face_vector_count: vectors.length,
        registration_status: 'REGISTERED',
      },
      token,
    };
  }

  getStudentById(studentId) {
    const id = requireNonEmptyString(studentId, 'student_id', { min: 4, max: 64 });
    const student = this.studentRepo.findPublicById(id);
    if (!student) {
      throw new NotFoundError('Student not found');
    }
    const hasFace = student.face_vector_dim > 0;
    const consentGranted = Boolean(student.consent_granted);
    return {
      ...student,
      consent_granted: consentGranted,
      has_face_data: hasFace,
      registration_status: hasFace && consentGranted ? 'REGISTERED' : 'PENDING',
    };
  }

  listStudents() {
    return this.studentRepo.listPublicAll().map((student) => {
      const hasFace = student.face_vector_dim > 0;
      const consentGranted = Boolean(student.consent_granted);
      return {
        ...student,
        consent_granted: consentGranted,
        has_face_data: hasFace,
        registration_status: hasFace && consentGranted ? 'REGISTERED' : 'PENDING',
      };
    });
  }

  updateFaceVectors(studentId, payload) {
    const id = requireNonEmptyString(studentId, 'student_id', { min: 4, max: 64 });
    if (payload?.consent_granted !== true) {
      throw new ValidationError(
        'Explicit consent (consent_granted: true) is required to update face vectors'
      );
    }

    const { vectors, dimension } = normalizeFaceVectorList(payload?.face_vectors);
    const faceDuplicate = this._findFaceDuplicate(vectors, id);
    if (faceDuplicate) {
      throw new ConflictError(
        'Matching facial data is already registered to another student',
        {
          field: 'face_vectors',
          match_percentage: faceDuplicate.match_percentage,
        }
      );
    }

    const encryptedVectors = encryptFaceVector(
      vectors,
      this.config.faceEncryptionKey
    );

    const now = new Date().toISOString();
    const consentTimestamp =
      typeof payload?.consent_timestamp === 'string' &&
      !Number.isNaN(Date.parse(payload.consent_timestamp))
        ? new Date(payload.consent_timestamp).toISOString()
        : now;

    const modelVersion = payload?.face_model_version
      ? requireNonEmptyString(payload.face_model_version, 'face_model_version', {
          min: 2,
          max: 64,
        })
      : 'contineo-embed-v1';

    const updated = this.studentRepo.updateFaceVectors(id, {
      face_vector_encrypted: encryptedVectors,
      face_vector_dim: dimension,
      face_model_version: modelVersion,
      consent_timestamp: consentTimestamp,
      updated_at: now,
    });

    if (!updated) {
      throw new NotFoundError('Student not found');
    }

    return {
      ...updated,
      consent_granted: Boolean(updated.consent_granted),
      has_face_data: true,
      face_vector_count: vectors.length,
      registration_status: 'REGISTERED',
    };
  }
}
