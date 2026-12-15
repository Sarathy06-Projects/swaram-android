import { createRealtime } from "@neon/realtime/server";
import { drizzleAdapter } from "@neon/realtime-drizzle";
import { desc, eq } from "drizzle-orm";
import { getDb } from "@/lib/database/client";
import { transcripts } from "@/lib/database/schema";
import { requireEnv } from "@/lib/utils/env";

function extractDbName(): string {
  const dbUrl = process.env.DATABASE_URL;
  if (!dbUrl) return "neondb";
  try {
    const pathname = new URL(dbUrl).pathname.replace(/^\//, "");
    return pathname || "neondb";
  } catch {
    return "neondb";
  }
}

export function getRealtimeServer() {
  const secret = requireEnv("NEON_REALTIME_SECRET");
  return createRealtime({
    secret,
    db: extractDbName(),
    adapter: drizzleAdapter(),
  });
}

export async function sealUserTranscriptsQuery(userId: string) {
  const db = getDb();
  const realtime = getRealtimeServer();

  // Each selected key must match its PostgreSQL column name for @neon/realtime-drizzle.
  const query = db
    .select({
      id: transcripts.id,
      user_id: transcripts.userId,
      job_id: transcripts.jobId,
      transcript_text: transcripts.transcriptText,
      detected_language: transcripts.detectedLanguage,
      confidence: transcripts.confidence,
      created_at: transcripts.createdAt,
    })
    .from(transcripts)
    .where(eq(transcripts.userId, userId))
    .orderBy(desc(transcripts.createdAt))
    .limit(50);

  return realtime.seal({ query });
}
