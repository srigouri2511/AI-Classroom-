import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const projectRoot = path.resolve(__dirname, '..', '..', '..');

export function loadConfig(overrides = {}) {
  const nodeEnv = overrides.nodeEnv ?? process.env.NODE_ENV ?? 'development';
  const jwtSecret = overrides.jwtSecret ?? process.env.JWT_SECRET;
  const faceEncryptionKey =
    overrides.faceEncryptionKey ?? process.env.FACE_ENCRYPTION_KEY;

  if (nodeEnv === 'production') {
    if (!jwtSecret || jwtSecret.length < 32) {
      throw new Error('JWT_SECRET must be set (>= 32 chars) in production.');
    }
    if (!faceEncryptionKey || faceEncryptionKey.length < 32) {
      throw new Error(
        'FACE_ENCRYPTION_KEY must be set (>= 32 chars) in production.'
      );
    }
  }

  const defaultDbPath = path.join(projectRoot, 'database', 'attendance.db');
  const rawDbPath = overrides.dbPath ?? process.env.DB_PATH ?? defaultDbPath;
  const resolvedDbPath =
    rawDbPath === ':memory:'
      ? ':memory:'
      : path.isAbsolute(rawDbPath)
        ? rawDbPath
        : path.resolve(projectRoot, 'backend', rawDbPath);

  const threshold = Number(
    overrides.faceMatchThreshold ?? process.env.FACE_MATCH_THRESHOLD ?? 75
  );
  const duplicateThreshold = Number(
    overrides.faceDuplicateThreshold ?? process.env.FACE_DUPLICATE_THRESHOLD ?? 90
  );

  return {
    nodeEnv,
    port: Number(overrides.port ?? process.env.PORT ?? 3000),
    dbPath: resolvedDbPath,
    schemaPath: path.join(projectRoot, 'database', 'schema.sql'),
    jwtSecret: jwtSecret || 'dev-only-insecure-jwt-secret-change-me-32bytes',
    faceEncryptionKey:
      faceEncryptionKey || 'dev-only-insecure-face-aes-key-change-me-32',
    faceMatchThreshold: Number.isFinite(threshold) ? threshold : 75,
    faceDuplicateThreshold: Number.isFinite(duplicateThreshold)
      ? duplicateThreshold
      : 90,
    tokenTtlSeconds: Number(
      overrides.tokenTtlSeconds ?? process.env.TOKEN_TTL_SECONDS ?? 28800
    ),
    maxBodyBytes: 2 * 1024 * 1024, // 2 MB JSON payload cap
  };
}
