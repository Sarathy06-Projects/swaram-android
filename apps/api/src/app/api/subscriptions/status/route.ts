import { refreshPlayEntitlements } from "@/lib/services/subscription.service";
import { NextResponse } from "next/server";
import { requireAuth } from "@/lib/auth/session";
import { getDb } from "@/lib/database/client";
import { handleApiError } from "@/lib/errors/api-error";
import { getUsageSummary } from "@/lib/services/usage.service";

export async function GET(request: Request) {
  try {
    const auth = await requireAuth(request);
    await refreshPlayEntitlements(auth.userId);
    const db = getDb();

    const usage = await getUsageSummary(db, auth.userId);
    return NextResponse.json({
      planName: usage.planName,
      productId: usage.productId,
      subscriptionStatus: usage.subscriptionStatus,
      monthlyAllowanceMinutes: usage.monthlyAllowanceMinutes,
      expiresAt: usage.subscriptionExpiresAt,
      usage,
    });
  } catch (error) {
    return handleApiError(error);
  }
}
