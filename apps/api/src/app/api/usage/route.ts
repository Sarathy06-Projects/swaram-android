import { NextResponse } from "next/server";
import { requireAuth } from "@/lib/auth/session";
import { getDb } from "@/lib/database/client";
import { handleApiError } from "@/lib/errors/api-error";
import { getUsageSummary } from "@/lib/services/usage.service";

export async function GET(request: Request) {
  try {
    const auth = await requireAuth(request);
    const db = getDb();
    const summary = await getUsageSummary(db, auth.userId);

    return NextResponse.json(summary);
  } catch (error) {
    return handleApiError(error);
  }
}
