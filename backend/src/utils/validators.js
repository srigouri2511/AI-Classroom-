import { ValidationError } from './errors.js';

const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const USN_RE = /^[A-Z0-9_-]{4,24}$/;

export function requireNonEmptyString(value, fieldName, { min = 1, max = 200 } = {}) {
  if (typeof value !== 'string') {
    throw new ValidationError(`${fieldName} must be a string`);
  }
  const trimmed = value.trim();
  if (trimmed.length < min || trimmed.length > max) {
    throw new ValidationError(
      `${fieldName} must be between ${min} and ${max} characters`
    );
  }
  return trimmed;
}

export function validateEmail(email, fieldName = 'email') {
  const normalized = requireNonEmptyString(email, fieldName, { min: 5, max: 254 }).toLowerCase();
  if (!EMAIL_RE.test(normalized)) {
    throw new ValidationError(`${fieldName} is not a valid email address`);
  }
  return normalized;
}

export function validateUsn(usn) {
  const normalized = requireNonEmptyString(usn, 'usn', { min: 4, max: 24 }).toUpperCase();
  if (!USN_RE.test(normalized)) {
    throw new ValidationError(
      'usn must contain 4-24 alphanumeric characters, hyphens, or underscores'
    );
  }
  return normalized;
}

export function validatePassword(password) {
  if (typeof password !== 'string' || password.length < 8 || password.length > 128) {
    throw new ValidationError('password must be between 8 and 128 characters');
  }
  return password;
}

export function normalizeVector(vec, label = 'face_vector') {
  if (!Array.isArray(vec) || vec.length < 8 || vec.length > 2048) {
    throw new ValidationError(
      `${label} must be a numeric embedding array of length 8..2048`
    );
  }
  let sumSq = 0;
  const cleaned = vec.map((v, idx) => {
    if (typeof v !== 'number' || !Number.isFinite(v)) {
      throw new ValidationError(`${label}[${idx}] must be a finite number`);
    }
    sumSq += v * v;
    return v;
  });

  const norm = Math.sqrt(sumSq);
  if (norm === 0) {
    throw new ValidationError(`${label} cannot be a zero vector`);
  }
  return cleaned.map((v) => Number((v / norm).toFixed(8)));
}

export function normalizeFaceVectorList(faceVectors) {
  if (!Array.isArray(faceVectors) || faceVectors.length === 0 || faceVectors.length > 10) {
    throw new ValidationError(
      'face_vectors must be a non-empty array of 1 to 10 embedding vectors'
    );
  }
  const normalized = faceVectors.map((vec, i) =>
    normalizeVector(vec, `face_vectors[${i}]`)
  );
  const dim = normalized[0].length;
  for (let i = 1; i < normalized.length; i++) {
    if (normalized[i].length !== dim) {
      throw new ValidationError(
        'All face_vectors for a student must share the same dimensionality'
      );
    }
  }
  return { vectors: normalized, dimension: dim };
}
