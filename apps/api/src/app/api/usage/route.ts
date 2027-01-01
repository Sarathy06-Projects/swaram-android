import { refreshPlayEntitlements } from "@/lib/services/subscription.service";
import { NextResponse } from "next/server";
import { requireAuth } from "@/lib/auth/session";
import { getDb } from "@/lib/database/client";
import { handleApiError } from "@/lib/errors/api-error";
import { getPlanCatalog, getUsageSummary } from "@/lib/services/usage.service";

export async function GET(request: Request) {
  try {
    const auth = await requireAuth(request);
    await refreshPlayEntitlements(auth.userId);
    const db = getDb();
    const [summary, plans] = await Promise.all([
      getUsageSummary(db, auth.userId),
      getPlanCatalog(db),
    ]);

    return NextResponse.json({ ...summary, plans });
  } catch (error) {
    return handleApiError(error);
  }
}
