import { createHash } from "node:crypto";
import { getPlanConfig } from "@/lib/utils/env";
import { and, desc, eq, gt, inArray, lte, ne, or } from "drizzle-orm";
import { getDb, getTransactionalDb, type TransactionalDatabaseClient } from "@/lib/database/client";
import {
  subscriptionProducts,
  subscriptions,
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
  if (!getPlanConfig().paidProductIds.includes(input.productId)) {
    throw new BadRequestError("Unknown subscription product", "UNKNOWN_PRODUCT");
  }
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

  const checkedAt = new Date();
  const verified = await verifyGooglePlaySubscription({
    productId: input.productId,
    purchaseToken: input.purchaseToken,
  });

  const accountId = createHash("sha256").update(userId).digest("hex");
  if (verified.accountId && verified.accountId !== accountId) {
    throw new ConflictError("Purchase belongs to another Swaram account", "ACCOUNT_MISMATCH");
  }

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

    if (!existingByToken && !verified.accountId) {
      throw new BadRequestError("No Swaram account on this purchase", "ACCOUNT_REQUIRED");
    }
    const now = new Date();
    const [savedSub] = await tx
      .insert(subscriptions)
      .values({
        userId,
        productId: verified.productId,
        purchaseToken: verified.purchaseToken,
        orderId: verified.orderId,
        status: verified.status,
        startedAt: verified.startedAt,
        expiresAt: verified.expiresAt,
      })
      .onConflictDoUpdate({
        target: subscriptions.purchaseToken,
        setWhere: and(
          eq(subscriptions.userId, userId),
          eq(subscriptions.productId, verified.productId),
          lte(subscriptions.updatedAt, checkedAt),
        ),
        set: {
          startedAt: verified.startedAt,
          status: verified.status,
          orderId: verified.orderId,
          expiresAt: verified.expiresAt,
          updatedAt: now,
        },
      })
      .returning({
        productId: subscriptions.productId,
        status: subscriptions.status,
        startedAt: subscriptions.startedAt,
        expiresAt: subscriptions.expiresAt,
      });

    if (!savedSub) {
      throw new ConflictError("Purchase changed during verification. Restore purchases.", "PURCHASE_CONFLICT");
    }

    // Usage is reconciled by getOrCreateCurrentUsagePeriod, never by extending an old cycle.
    return {
      isEntitled: ["active", "canceled", "in_grace_period"].includes(savedSub.status) &&
        savedSub.startedAt <= now && savedSub.expiresAt > now,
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

// Reconcile on use, including renewals during which the app was closed.
// A callback from the device alone cannot report a refund or payment hold.
const pendingRefreshes = new Map<string, Promise<void>>();

export function refreshPlayEntitlements(userId: string): Promise<void> {
  const pending = pendingRefreshes.get(userId);
  if (pending) return pending;
  const refresh = refreshPlayEntitlementsOnce(userId).finally(() => {
    pendingRefreshes.delete(userId);
  });
  pendingRefreshes.set(userId, refresh);
  return refresh;
}

async function refreshPlayEntitlementsOnce(userId: string) {
  const now = Date.now();
  const candidates = await getDb().select({
    productId: subscriptions.productId,
    purchaseToken: subscriptions.purchaseToken,
    updatedAt: subscriptions.updatedAt,
    expiresAt: subscriptions.expiresAt,
  }).from(subscriptions).where(and(
    eq(subscriptions.userId, userId),
    inArray(subscriptions.productId, getPlanConfig().paidProductIds),
    ne(subscriptions.status, "expired"),
    // Play stops returning purchase tokens long after their expiry.
    gt(subscriptions.expiresAt, new Date(now - 30 * 86_400_000)),
    or(
      lte(subscriptions.updatedAt, new Date(now - 15 * 60_000)),
      lte(subscriptions.expiresAt, new Date(now)),
    ),
  )).orderBy(desc(subscriptions.expiresAt)).limit(4);

  for (const candidate of candidates) {
    if (candidate.expiresAt.getTime() <= now &&
        candidate.updatedAt >= candidate.expiresAt &&
        candidate.updatedAt.getTime() > now - 15 * 60_000) continue;
    try {
      await verifyAndSyncSubscription(getTransactionalDb(), userId, candidate);
    } catch (error) {
      // Do not extend the last confirmed expiry during a Play outage.
      if (error instanceof ConflictError && error.code === "PURCHASE_CONFLICT") continue;
      if (error instanceof BadRequestError && error.code === "INVALID_PURCHASE_TOKEN") {
        await getDb().update(subscriptions).set({status:"expired", updatedAt:new Date()}).where(and(
          eq(subscriptions.userId, userId),
          eq(subscriptions.purchaseToken, candidate.purchaseToken),
          lte(subscriptions.updatedAt, new Date(now)),
        ));
        continue;
      }
      if (candidate.expiresAt.getTime() <= now) throw error;
    }
  }
}
