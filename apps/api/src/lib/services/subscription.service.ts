import { and, eq, gt } from "drizzle-orm";
import type { TransactionalDatabaseClient } from "@/lib/database/client";
import {
  subscriptionProducts,
  subscriptions,
  usagePeriods,
} from "@/lib/database/schema";
import { BadRequestError, ConflictError } from "@/lib/errors/api-error";
import { verifyGooglePlaySubscription } from "@/lib/google-play/service";
import { ensureDefaultProducts } from "./usage.service";

export async function verifyAndSyncSubscription(
  txDb: TransactionalDatabaseClient,
  userId: string,
  input: {
    productId: string;
    purchaseToken: string;
    orderId?: string;
  },
) {
  await ensureDefaultProducts(txDb);

  const [product] = await txDb
    .select()
    .from(subscriptionProducts)
    .where(
      and(
        eq(subscriptionProducts.productId, input.productId),
        eq(subscriptionProducts.isActive, true),
      ),
    )
    .limit(1);

  if (!product) {
    throw new BadRequestError("Unknown or inactive subscription product", "UNKNOWN_PRODUCT");
  }

  const verified = await verifyGooglePlaySubscription({
    productId: input.productId,
    purchaseToken: input.purchaseToken,
  });

  return txDb.transaction(async (tx) => {
    const [existingByToken] = await tx
      .select()
      .from(subscriptions)
      .where(eq(subscriptions.purchaseToken, verified.purchaseToken))
      .limit(1);

    if (existingByToken && existingByToken.userId !== userId) {
      throw new ConflictError(
        "Purchase token is already associated with another account",
        "DUPLICATE_PURCHASE_TOKEN",
      );
    }

    const now = new Date();
    const [savedSub] = await tx
      .insert(subscriptions)
      .values({
        userId,
        productId: verified.productId,
        purchaseToken: verified.purchaseToken,
        orderId: verified.orderId ?? input.orderId ?? null,
        status: verified.status,
        startedAt: verified.startedAt,
        expiresAt: verified.expiresAt,
      })
      .onConflictDoUpdate({
        target: subscriptions.purchaseToken,
        set: {
          status: verified.status,
          orderId: verified.orderId ?? input.orderId ?? null,
          expiresAt: verified.expiresAt,
          updatedAt: now,
        },
      })
      .returning();

    const isEntitled =
      ["active", "canceled", "in_grace_period"].includes(verified.status) &&
      verified.expiresAt > now;

    if (isEntitled) {
      const allocatedSeconds = product.monthlyMinutes * 60;
      const updated = await tx
        .update(usagePeriods)
        .set({
          allocatedSeconds,
          periodEnd: verified.expiresAt,
          updatedAt: now,
        })
        .where(
          and(
            eq(usagePeriods.userId, userId),
            gt(usagePeriods.periodEnd, now),
          ),
        )
        .returning();

      if (updated.length === 0) {
        await tx
          .insert(usagePeriods)
          .values({
            userId,
            periodStart: verified.startedAt,
            periodEnd: verified.expiresAt,
            allocatedSeconds,
            consumedSeconds: 0,
          })
          .onConflictDoNothing();
      }
    }

    return {
      isEntitled,
      subscription: savedSub,
      product: {
        productId: product.productId,
        planName: product.planName,
        monthlyMinutes: product.monthlyMinutes,
      },
      autoRenewing: verified.autoRenewing,
    };
  });
}
