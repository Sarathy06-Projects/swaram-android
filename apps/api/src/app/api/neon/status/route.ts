import { sql } from "drizzle-orm";
import { NextResponse } from "next/server";
import { getDb } from "@/lib/database/client";
import { listAiGatewayModels } from "@/lib/neon/ai-gateway";
import { getRealtimeServer } from "@/lib/neon/realtime";
import { checkStorageBucketHealth } from "@/lib/neon/storage";

export async function GET() {
  const db = getDb();
  let postgresOk = false;
  try {
    await db.execute(sql`SELECT 1`);
    postgresOk = true;
  } catch {
    postgresOk = false;
  }

  let storage: { connected: boolean; bucket: string; objectCount: number } | { connected: false } = {
    connected: false,
  };
  try {
    storage = await checkStorageBucketHealth();
  } catch {
    storage = { connected: false };
  }

  let aiGateway;
  try {
    aiGateway = await listAiGatewayModels();
  } catch {
    aiGateway = { reachable: false, totalModels: 0, enabledModels: 0 };
  }

  let realtimeConfigured = false;
  try {
    getRealtimeServer();
    realtimeConfigured = Boolean(process.env.NEON_REALTIME_URL);
  } catch {
    realtimeConfigured = false;
  }

  const functionUrl =
    process.env.NEON_BRANCH_ID && process.env.NEON_FUNCTION_HOST_SUFFIX
      ? `https://${process.env.NEON_BRANCH_ID}-hello${process.env.NEON_FUNCTION_HOST_SUFFIX}`
      : null;

  return NextResponse.json({
    branch: process.env.NEON_BRANCH ?? null,
    postgres: { connected: postgresOk },
    auth: {
      configured: Boolean(
        process.env.NEON_AUTH_BASE_URL && process.env.NEON_AUTH_COOKIE_SECRET,
      ),
      baseUrl: process.env.NEON_AUTH_BASE_URL ?? null,
    },
    objectStorage: storage,
    aiGateway,
    realtime: { configured: realtimeConfigured },
    functions: { helloUrl: functionUrl },
    deepgram: { configured: Boolean(process.env.DEEPGRAM_API_KEY) },
  });
}
