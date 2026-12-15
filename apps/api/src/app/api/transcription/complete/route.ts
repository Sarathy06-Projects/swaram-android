import { NextResponse } from "next/server";
import { requireAuth } from "@/lib/auth/session";
import { getTransactionalDb } from "@/lib/database/client";
import { handleApiError } from "@/lib/errors/api-error";
import { completeTranscriptionJob } from "@/lib/services/transcription.service";
import { enforceRateLimit } from "@/lib/utils/rate-limit";
import { completeTranscriptionSchema } from "@/lib/validation/schemas";

export async function POST(request: Request) {
  try {
    const auth = await requireAuth(request);
    enforceRateLimit(`tx_complete:${auth.userId}`, 60, 60_000);

    const body = await request.json();
    const input = completeTranscriptionSchema.parse(body);

    const txDb = getTransactionalDb();
    const result = await completeTranscriptionJob(txDb, auth.userId, input);

    return NextResponse.json(result);
  } catch (error) {
    return handleApiError(error);
  }
}
