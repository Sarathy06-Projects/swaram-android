import { and, desc, eq, gt, lte, sql } from "drizzle-orm";
import type { DatabaseClient, TransactionalDatabaseClient } from "@/lib/database/client";

type AnyDb = DatabaseClient | TransactionalDatabaseClient;
import {
  subscriptionProducts,
  subscriptions,
  usagePeriods,
} from "@/lib/database/schema";
import { getPlanConfig } from "@/lib/utils/env";

export interface UsageSummary {
  planName: string;
  productId: string;
  subscriptionStatus: string;
  monthlyAllowanceMinutes: number;
  allocatedSeconds: number;
  consumedSeconds: number;
  remainingSeconds: number;
  usedMinutes: number;
  remainingMinutes: number;
  periodStart: string;
  periodEnd: string;
}

export function calculateChargeableSeconds(
  rawDurationSeconds: number,
  maxAuthorizedSeconds: number,
): number {
  if (!Number.isFinite(rawDurationSeconds) || rawDurationSeconds <= 0) {
    return 0;
  }
  const rounded = Math.ceil(rawDurationSeconds);
  return Math.max(0, Math.min(rounded, maxAuthorizedSeconds));
}

export function getCalendarMonthBounds(now = new Date()): {
  periodStart: Date;
  periodEnd: Date;
} {
  const periodStart = new Date(
    Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), 1, 0, 0, 0, 0),
  );
  const periodEnd = new Date(
    Date.UTC(now.getUTCFullYear(), now.getUTCMonth() + 1, 1, 0, 0, 0, 0),
  );
  return { periodStart, periodEnd };
}

let defaultProductsEnsured = false;

export async function ensureDefaultProducts(db: AnyDb): Promise<void> {
  if (defaultProductsEnsured) {
    return;
  }
  const config = getPlanConfig();
  await db
    .insert(subscriptionProducts)
    .values([
      {
        productId: config.freeProductId,
        planName: config.freePlanName,
        monthlyMinutes: config.freeMonthlyMinutes,
        billingPeriod: "free",
        isActive: true,
      },
      {
        productId: config.proProductId,
        planName: config.proPlanName,
        monthlyMinutes: config.proMonthlyMinutes,
        billingPeriod: "monthly",
        isActive: true,
      },
    ])
    .onConflictDoNothing({ target: subscriptionProducts.productId });
  defaultProductsEnsured = true;
}

export async function getActiveEntitlement(db: DatabaseClient, userId: string) {
  const now = new Date();
  const config = getPlanConfig();

  const [activeSub] = await db
    .select({
      subscription: subscriptions,
      product: subscriptionProducts,
    })
    .from(subscriptions)
    .innerJoin(
      subscriptionProducts,
      eq(subscriptions.productId, subscriptionProducts.productId),
    )
    .where(
      and(
        eq(subscriptions.userId, userId),
        gt(subscriptions.expiresAt, now),
      ),
    )
    .orderBy(desc(subscriptions.expiresAt))
    .limit(1);

  if (
    activeSub &&
    ["active", "canceled", "in_grace_period"].includes(activeSub.subscription.status)
  ) {
    return {
      productId: activeSub.product.productId,
      planName: activeSub.product.planName,
      monthlyMinutes: activeSub.product.monthlyMinutes,
      subscriptionStatus: activeSub.subscription.status,
      periodStart: activeSub.subscription.startedAt,
      periodEnd: activeSub.subscription.expiresAt,
    };
  }

  const { periodStart, periodEnd } = getCalendarMonthBounds(now);
  return {
    productId: config.freeProductId,
    planName: config.freePlanName,
    monthlyMinutes: config.freeMonthlyMinutes,
    subscriptionStatus: "free",
    periodStart,
    periodEnd,
  };
}

export async function getOrCreateCurrentUsagePeriod(
  db: DatabaseClient,
  userId: string,
) {
  await ensureDefaultProducts(db);
  const now = new Date();
  const [entitlement, existingRows] = await Promise.all([
    getActiveEntitlement(db, userId),
    db
      .select()
      .from(usagePeriods)
      .where(
        and(
          eq(usagePeriods.userId, userId),
          lte(usagePeriods.periodStart, now),
          gt(usagePeriods.periodEnd, now),
        ),
      )
      .orderBy(desc(usagePeriods.periodEnd))
      .limit(1),
  ]);
  const allocatedSeconds = entitlement.monthlyMinutes * 60;
  const existing = existingRows[0];

  if (existing) {
    if (existing.allocatedSeconds < allocatedSeconds) {
      const [updated] = await db
        .update(usagePeriods)
        .set({
          allocatedSeconds,
          periodEnd: entitlement.periodEnd,
          updatedAt: now,
        })
        .where(eq(usagePeriods.id, existing.id))
        .returning();
      return { period: updated ?? existing, entitlement };
    }
    return { period: existing, entitlement };
  }

  const [created] = await db
    .insert(usagePeriods)
    .values({
      userId,
      periodStart: entitlement.periodStart,
      periodEnd: entitlement.periodEnd,
      allocatedSeconds,
      consumedSeconds: 0,
    })
    .onConflictDoUpdate({
      target: [
        usagePeriods.userId,
        usagePeriods.periodStart,
        usagePeriods.periodEnd,
      ],
      set: {
        allocatedSeconds: sql`GREATEST(${usagePeriods.allocatedSeconds}, ${allocatedSeconds})`,
        updatedAt: now,
      },
    })
    .returning();

  if (!created) {
    throw new Error("Failed to create or fetch usage period");
  }

  return { period: created, entitlement };
}

export async function getUsageSummary(
  db: DatabaseClient,
  userId: string,
): Promise<UsageSummary> {
  const { period, entitlement } = await getOrCreateCurrentUsagePeriod(db, userId);
  const remainingSeconds = Math.max(0, period.allocatedSeconds - period.consumedSeconds);

  return {
    planName: entitlement.planName,
    productId: entitlement.productId,
    subscriptionStatus: entitlement.subscriptionStatus,
    monthlyAllowanceMinutes: entitlement.monthlyMinutes,
    allocatedSeconds: period.allocatedSeconds,
    consumedSeconds: period.consumedSeconds,
    remainingSeconds,
    usedMinutes: Math.floor(period.consumedSeconds / 60),
    remainingMinutes: Math.floor(remainingSeconds / 60),
    periodStart: period.periodStart.toISOString(),
    periodEnd: period.periodEnd.toISOString(),
  };
}
