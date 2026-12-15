import { desc, eq } from "drizzle-orm";
import { NextResponse } from "next/server";
import { requireAuth } from "@/lib/auth/session";
import { getDb } from "@/lib/database/client";
import { subscriptions } from "@/lib/database/schema";
import { handleApiError } from "@/lib/errors/api-error";
import { getUsageSummary } from "@/lib/services/usage.service";

export async function GET(request: Request) {
  try {
    const auth = await requireAuth(request);
    const db = getDb();

    const usage = await getUsageSummary(db, auth.userId);
    const [latestSub] = await db
      .select()
      .from(subscriptions)
      .where(eq(subscriptions.userId, auth.userId))
      .orderBy(desc(subscriptions.expiresAt))
      .limit(1);

    return NextResponse.json({
      planName: usage.planName,
      productId: usage.productId,
      subscriptionStatus: usage.subscriptionStatus,
      monthlyAllowanceMinutes: usage.monthlyAllowanceMinutes,
      expiresAt: latestSub ? latestSub.expiresAt.toISOString() : usage.periodEnd,
      usage,
    });
  } catch (error) {
    return handleApiError(error);
  }
}
