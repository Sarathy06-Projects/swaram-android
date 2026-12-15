import { and, desc, eq, gte, gt, lte, sql } from "drizzle-orm";
import type {
  AnyDatabaseClient,
  DatabaseClient,
} from "@/lib/database/client";

type AnyDb = AnyDatabaseClient;
import {
  subscriptionProducts,
  subscriptions,
  usageLedger,
  usagePeriods,
} from "@/lib/database/schema";
import { getPlanConfig } from "@/lib/utils/env";

export interface WeeklyActivityDay {
  dayLabel: string;
  date: string;
  seconds: number;
  minutes: number;
  isToday: boolean;
}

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
  weeklyTotalMinutes: number;
  weeklyActivity: WeeklyActivityDay[];
}

const WEEKDAY_LABELS = ["M", "T", "W", "T", "F", "S", "S"] as const;

export function buildWeeklyActivitySeries(
  entries: ReadonlyArray<{ createdAt: Date; secondsCharged: number }>,
  now = new Date(),
): { weeklyTotalMinutes: number; weeklyActivity: WeeklyActivityDay[] } {
  const utcDay = now.getUTCDay(); // 0=Sun, 1=Mon, ..., 6=Sat
  const daysSinceMonday = utcDay === 0 ? 6 : utcDay - 1;
  const mondayStart = new Date(
    Date.UTC(
      now.getUTCFullYear(),
      now.getUTCMonth(),
      now.getUTCDate() - daysSinceMonday,
      0,
      0,
      0,
      0,
    ),
  );
  const todayKey = now.toISOString().slice(0, 10);

  const dayTotals = new Map<string, number>();
  for (const entry of entries) {
    const key = entry.createdAt.toISOString().slice(0, 10);
    dayTotals.set(key, (dayTotals.get(key) ?? 0) + Math.max(0, entry.secondsCharged));
  }

  let totalSec = 0;
  const weeklyActivity: WeeklyActivityDay[] = WEEKDAY_LABELS.map((label, idx) => {
    const dayDate = new Date(mondayStart.getTime() + idx * 86_400_000);
    const key = dayDate.toISOString().slice(0, 10);
    const seconds = dayTotals.get(key) ?? 0;
    totalSec += seconds;
    return {
      dayLabel: label,
      date: key,
      seconds,
      minutes: seconds > 0 ? Math.max(1, Math.round(seconds / 60)) : 0,
      isToday: key === todayKey,
    };
  });

  const weeklyTotalMinutes =
    totalSec > 0 ? Math.max(1, Math.round(totalSec / 60)) : 0;
  return { weeklyTotalMinutes, weeklyActivity };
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

export async function getActiveEntitlement(db: AnyDb, userId: string) {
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
  const now = new Date();
  const utcDay = now.getUTCDay();
  const daysSinceMonday = utcDay === 0 ? 6 : utcDay - 1;
  const mondayStart = new Date(
    Date.UTC(
      now.getUTCFullYear(),
      now.getUTCMonth(),
      now.getUTCDate() - daysSinceMonday,
      0,
      0,
      0,
      0,
    ),
  );

  const [{ period, entitlement }, weeklyRows] = await Promise.all([
    getOrCreateCurrentUsagePeriod(db, userId),
    db
      .select({
        createdAt: usageLedger.createdAt,
        secondsCharged: usageLedger.secondsCharged,
      })
      .from(usageLedger)
      .where(
        and(
          eq(usageLedger.userId, userId),
          gte(usageLedger.createdAt, mondayStart),
        ),
      ),
  ]);

  const remainingSeconds = Math.max(0, period.allocatedSeconds - period.consumedSeconds);
  const { weeklyTotalMinutes, weeklyActivity } = buildWeeklyActivitySeries(
    weeklyRows,
    now,
  );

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
    weeklyTotalMinutes,
    weeklyActivity,
  };
}
