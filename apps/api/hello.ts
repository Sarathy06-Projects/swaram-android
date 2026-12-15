import { attachDatabasePool } from "@neon/functions";
import { Pool } from "pg";

const pool = new Pool({
  connectionString: process.env.DATABASE_URL,
  max: 5,
});
attachDatabasePool(pool);

export default async function hello(): Promise<Response> {
  const { rows } = await pool.query<{ user_count: number }>(
    "SELECT count(*)::int AS user_count FROM users",
  );
  return Response.json({
    ok: true,
    service: "svaram-neon-function",
    branch: process.env.NEON_BRANCH ?? "unknown",
    userCount: rows[0]?.user_count ?? 0,
  });
}
