import { NextResponse } from "next/server";
import { requireAuth } from "@/lib/auth/session";
import { getTransactionalDb } from "@/lib/database/client";
import { handleApiError } from "@/lib/errors/api-error";
import { verifyAndSyncSubscription } from "@/lib/services/subscription.service";
import { enforceRateLimit } from "@/lib/utils/rate-limit";
import { verifySubscriptionSchema } from "@/lib/validation/schemas";

export async function POST(request: Request) {
  try {
    const auth = await requireAuth(request);
    enforceRateLimit(`sub_verify:${auth.userId}`, 10, 60_000);

    const body = await request.json();
    const input = verifySubscriptionSchema.parse(body);

    const txDb = getTransactionalDb();
    const result = await verifyAndSyncSubscription(txDb, auth.userId, input);

    return NextResponse.json(result);
  } catch (error) {
    return handleApiError(error);
  }
}
