import { NextResponse } from "next/server";
import { requireAuth } from "@/lib/auth/session";
import { getDb } from "@/lib/database/client";
import { handleApiError } from "@/lib/errors/api-error";
import { authorizeTranscriptionJob } from "@/lib/services/transcription.service";
import { enforceRateLimit } from "@/lib/utils/rate-limit";
import { authorizeTranscriptionSchema } from "@/lib/validation/schemas";

export async function POST(request: Request) {
  try {
    const auth = await requireAuth(request);
    enforceRateLimit(`tx_auth:${auth.userId}`, 30, 60_000);

    const body = await request.json().catch(() => ({}));
    const input = authorizeTranscriptionSchema.parse(body);

    const db = getDb();
    const result = await authorizeTranscriptionJob(db, auth.userId, input);

    return NextResponse.json(result);
  } catch (error) {
    return handleApiError(error);
  }
}
