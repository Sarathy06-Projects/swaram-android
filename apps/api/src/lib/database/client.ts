import { neon, Pool } from "@neondatabase/serverless";
import { drizzle as drizzleHttp } from "drizzle-orm/neon-http";
import { drizzle as drizzleServerless } from "drizzle-orm/neon-serverless";
import * as schema from "./schema";

function getDatabaseUrl(): string {
  const url = process.env.DATABASE_URL;
  if (!url) {
    throw new Error("DATABASE_URL environment variable is not set");
  }
  return url;
}

let cachedHttpDb: ReturnType<typeof drizzleHttp<typeof schema>> | null = null;
let cachedPool: Pool | null = null;

/**
 * Lightweight HTTP-based Drizzle client for single-query serverless routes
 * using the pooled DATABASE_URL connection string.
 */
export function getDb() {
  if (!cachedHttpDb) {
    const sql = neon(getDatabaseUrl());
    cachedHttpDb = drizzleHttp(sql, { schema });
  }
  return cachedHttpDb;
}

/**
 * WebSocket-pooled Drizzle client supporting interactive ACID transactions
 * (used for atomic usage deduction and subscription updates).
 */
export function getTransactionalDb() {
  if (!cachedPool) {
    cachedPool = new Pool({ connectionString: getDatabaseUrl() });
  }
  return drizzleServerless(cachedPool, { schema });
}

export type DatabaseClient = ReturnType<typeof getDb>;
export type TransactionalDatabaseClient = ReturnType<typeof getTransactionalDb>;
export type TransactionClient = Parameters<
  Parameters<TransactionalDatabaseClient["transaction"]>[0]
>[0];
export type AnyDatabaseClient =
  | DatabaseClient
  | TransactionalDatabaseClient
  | TransactionClient;
