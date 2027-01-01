import { and, desc, eq, gte, gt, inArray, lt, lte, sql } from "drizzle-orm";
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
  subscriptionExpiresAt: string | null;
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

const productSeeds = new WeakMap<AnyDb, Promise<void>>();

export async function ensureDefaultProducts(db: AnyDb): Promise<void> {
  // A transaction can roll back. Never mark a seed inside it as globally committed.
  const existing = productSeeds.get(db);
  if (existing) return existing;
  const pending = seedDefaultProducts(db).catch((error: unknown) => {
    productSeeds.delete(db);
    throw error;
  });
  productSeeds.set(db, pending);
  return pending;
}

async function seedDefaultProducts(db: AnyDb): Promise<void> {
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
      ...(config.maxProductId ? [{
        productId: config.maxProductId,
        planName: "Max",
        monthlyMinutes: config.maxMonthlyMinutes,
        billingPeriod: "yearly",
        isActive: true,
      }] : []),
    ])
    .onConflictDoNothing({ target: subscriptionProducts.productId });
}

// Anchor each monthly allowance to the original purchase day in UTC.
// Clamp short months independently so a January 31 purchase returns to March 31.
export function allowanceWindow(start: Date, expiry: Date, now: Date) {
  const anniversary = (offset: number) => {
    const date = new Date(start);
    date.setUTCDate(1);
    date.setUTCFullYear(now.getUTCFullYear(), now.getUTCMonth() + offset, 1);
    const last = new Date(Date.UTC(date.getUTCFullYear(), date.getUTCMonth() + 1, 0));
    date.setUTCDate(Math.min(start.getUTCDate(), last.getUTCDate()));
    return date;
  };
  const current = anniversary(0);
  const periodStart = current > now ? anniversary(-1) : current;
  const next = current > now ? current : anniversary(1);
  return { periodStart, periodEnd: next < expiry ? next : expiry };
}

export async function getPlanCatalog(db: AnyDb) {
  await ensureDefaultProducts(db);
  const config = getPlanConfig();
  const catalog = await db.select({
    productId: subscriptionProducts.productId,
    planName: subscriptionProducts.planName,
    monthlyMinutes: subscriptionProducts.monthlyMinutes,
    billingPeriod: subscriptionProducts.billingPeriod,
  }).from(subscriptionProducts).where(and(
    eq(subscriptionProducts.isActive, true),
    inArray(subscriptionProducts.productId, [config.freeProductId, ...config.paidProductIds]),
  ));
  return catalog.filter((product) => product.billingPeriod === "free" ||
    (process.env.GOOGLE_PLAY_PACKAGE_NAME === "com.swaram.voiceapp" &&
     Boolean(process.env.GOOGLE_PLAY_SERVICE_ACCOUNT_JSON?.trim())));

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
        eq(subscriptionProducts.isActive, true),
        inArray(subscriptions.productId, config.paidProductIds),
        inArray(subscriptions.status, ["active", "canceled", "in_grace_period"]),
        lte(subscriptions.startedAt, now),
        gt(subscriptions.expiresAt, now),
      ),
    )
    .orderBy(desc(sql`case when ${subscriptionProducts.planName} = 'Max' then 1 else 0 end`), desc(subscriptions.expiresAt))
    .limit(1);

  if (activeSub) {
    const { startedAt, expiresAt } = activeSub.subscription;

    return {
      productId: activeSub.product.productId,
      planName: activeSub.product.planName,
      monthlyMinutes: activeSub.product.monthlyMinutes,
      subscriptionStatus: activeSub.subscription.status,
      ...allowanceWindow(startedAt, expiresAt, now),
      subscriptionExpiresAt: expiresAt.toISOString(),
    };
  }

  const { periodStart, periodEnd } = getCalendarMonthBounds(now);
  return {
    productId: config.freeProductId,
    planName: config.freePlanName,
    monthlyMinutes: config.freeMonthlyMinutes,
    subscriptionStatus: "free",
    subscriptionExpiresAt: null,
    periodStart,
    periodEnd,
  };
}

export async function getOrCreateCurrentUsagePeriod(
  db: AnyDb,
  userId: string,
) {
  await ensureDefaultProducts(db);
  const entitlement = await getActiveEntitlement(db, userId);
  const { periodStart, periodEnd } = entitlement;
  const allocatedSeconds = entitlement.monthlyMinutes * 60;
  const [existing] = await db.select().from(usagePeriods).where(and(
    eq(usagePeriods.userId, userId),
    eq(usagePeriods.periodStart, periodStart),
    eq(usagePeriods.periodEnd, periodEnd),
  )).limit(1);
  if (existing && existing.allocatedSeconds === allocatedSeconds) {
    return { period: existing, entitlement };
  }

  // New period boundaries can overlap legacy rows. Carry over only actual debits
  // inside this billing window. Concurrent restores never reset consumed seconds.
  const [ledger] = await db.select({
    used: sql<number>`coalesce(sum(${usageLedger.secondsCharged}), 0)::int`,
  }).from(usageLedger).where(and(
    eq(usageLedger.userId, userId),
    gte(usageLedger.createdAt, periodStart),
    lt(usageLedger.createdAt, periodEnd),
  ));

  const [created] = await db
    .insert(usagePeriods)
    .values({
      userId,
      periodStart: entitlement.periodStart,
      periodEnd: entitlement.periodEnd,
      allocatedSeconds,
      consumedSeconds: ledger?.used ?? 0,
    })
    .onConflictDoUpdate({
      target: [
        usagePeriods.userId,
        usagePeriods.periodStart,
        usagePeriods.periodEnd,
      ],
      set: {
        allocatedSeconds,
        updatedAt: new Date(),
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
        // At most seven rows cross the database boundary, regardless of activity.
        createdAt: sql<string>`date_trunc('day', ${usageLedger.createdAt} at time zone 'UTC')`.mapWith(
          (value: string) => new Date(`${value.replace(' ', 'T')}Z`),
        ),
        secondsCharged: sql<number>`sum(greatest(${usageLedger.secondsCharged}, 0))::int`,
      })
      .from(usageLedger)
      .where(
        and(
          eq(usageLedger.userId, userId),
          gte(usageLedger.createdAt, mondayStart),
          lt(usageLedger.createdAt, new Date(mondayStart.getTime() + 7 * 86_400_000)),
        ),
      )
      .groupBy(sql`date_trunc('day', ${usageLedger.createdAt} at time zone 'UTC')`),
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
    subscriptionExpiresAt: entitlement.subscriptionExpiresAt,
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
