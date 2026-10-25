import mysql from 'mysql2/promise';

/** One small pool to the Jhamgat database (read-only user). Missing config = the site still renders its defaults. */
let pool: mysql.Pool | null = null;

export function db(): mysql.Pool | null {
  if (!process.env.DATABASE_URL) return null;
  pool ??= mysql.createPool({ uri: process.env.DATABASE_URL, connectionLimit: 4, charset: 'utf8mb4', timezone: 'Z' });
  return pool;
}
