import { NextResponse } from "next/server";
import { requireAuth } from "@/lib/auth/session";
import { handleApiError } from "@/lib/errors/api-error";
import { sealUserTranscriptsQuery } from "@/lib/neon/realtime";

export async function POST(request: Request) {
  try {
    const auth = await requireAuth(request);
    const sealed = await sealUserTranscriptsQuery(auth.userId);
    return NextResponse.json({
      realtimeUrl: process.env.NEON_REALTIME_URL ?? null,
      sealedQuery: sealed,
    });
  } catch (error) {
    return handleApiError(error);
  }
}
