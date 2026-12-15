import { sql } from "drizzle-orm";
import { NextResponse } from "next/server";
import { getDb } from "@/lib/database/client";

export async function GET() {
  let database = "unconfigured";

  if (process.env.DATABASE_URL) {
    try {
      const db = getDb();
      await db.execute(sql`SELECT 1`);
      database = "connected";
    } catch {
      return NextResponse.json(
        {
          status: "degraded",
          service: "svaram-api",
          database: "error",
          timestamp: new Date().toISOString(),
        },
        { status: 503 },
      );
    }
  }

  return NextResponse.json({
    status: "ok",
    service: "svaram-api",
    database,
    timestamp: new Date().toISOString(),
  });
}
