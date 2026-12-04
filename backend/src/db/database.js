import fs from 'node:fs';
import path from 'node:path';
import { DatabaseSync } from 'node:sqlite';

export function initDatabase(config) {
  if (config.dbPath !== ':memory:') {
    fs.mkdirSync(path.dirname(config.dbPath), { recursive: true });
  }

  const db = new DatabaseSync(config.dbPath);
  db.exec('PRAGMA foreign_keys = ON;');
  if (config.dbPath !== ':memory:') {
    db.exec('PRAGMA journal_mode = WAL;');
  }

  const schemaSql = fs.readFileSync(config.schemaPath, 'utf8');
  db.exec(schemaSql);

  return db;
}

export function runInTransaction(db, fn) {
  db.exec('BEGIN IMMEDIATE;');
  try {
    const result = fn();
    db.exec('COMMIT;');
    return result;
  } catch (err) {
    try {
      db.exec('ROLLBACK;');
    } catch {
      // Ignore rollback failure if transaction already aborted
    }
    throw err;
  }
}
