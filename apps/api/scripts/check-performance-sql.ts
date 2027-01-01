import { loadEnvConfig } from "@next/env";
import { sql } from "drizzle-orm";
import { getDb } from "../src/lib/database/client";

// A single read-only fixture query: no user data, DDL, writes, or stress traffic.
loadEnvConfig(process.cwd());
async function main() {
  const db = getDb();
  const rows = await db.select({
    day: sql<string>`date_trunc('day', timestamptz '2026-12-16 01:30:00+05:30' at time zone 'UTC')`
      .mapWith((value: string) => new Date(`${value.replace(' ', 'T')}Z`)),
    seconds: sql<number>`(select sum(greatest(value, 0))::int from (values (30), (90), (-10)) as fixture(value))`,
  }).from(sql`(values (1)) as seed(n)`);
  if (rows[0]?.day.toISOString() !== "2026-12-15T00:00:00.000Z" || rows[0]?.seconds !== 120) {
    throw new Error("UTC aggregate SQL/driver mapping verification failed");
  }
  console.log("Read-only SQL check passed: UTC day mapping and nonnegative aggregation.");
}
main().catch(() => {
  console.error("Read-only SQL verification failed; database details withheld.");
  process.exitCode = 1;
});
