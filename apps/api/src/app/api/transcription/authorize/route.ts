import { refreshPlayEntitlements } from "@/lib/services/subscription.service";
import { NextResponse } from "next/server";
import { requireAuth } from "@/lib/auth/session";
import { getDb } from "@/lib/database/client";
import { BadRequestError, handleApiError } from "@/lib/errors/api-error";
import { authorizeTranscriptionJob } from "@/lib/services/transcription.service";
import { enforceRateLimit } from "@/lib/utils/rate-limit";
import { authorizeTranscriptionSchema } from "@/lib/validation/schemas";

export async function POST(request: Request) {
  let response: NextResponse;
  try {
    const auth = await requireAuth(request);
    enforceRateLimit(`tx_auth:${auth.userId}`, 30, 60_000);

    const body = await request.json().catch(() => {
      throw new BadRequestError("Invalid JSON body");
    });
    const input = authorizeTranscriptionSchema.parse(body);

    await refreshPlayEntitlements(auth.userId);
    const db = getDb();
    const result = await authorizeTranscriptionJob(db, auth.userId, input);

    response = NextResponse.json(result);
  } catch (error) {
    response = handleApiError(error);
  }
  response.headers.set("Cache-Control", "private, no-store");
  response.headers.set("Pragma", "no-cache");
  response.headers.set("Vary", "Authorization");
  return response;
}
