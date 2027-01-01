import { and, desc, eq, sql } from "drizzle-orm";
import type { DatabaseClient } from "@/lib/database/client";
import {
  transcripts,
  userNotifications,
} from "@/lib/database/schema";
import { getOrCreateCurrentUsagePeriod } from "./usage.service";

export interface SerializedNotification {
  id: string;
  sourceKey: string;
  category: string;
  title: string;
  body: string;
  actionRoute: string | null;
  isRead: boolean;
  createdAt: string;
}

export async function syncAndListNotifications(
  db: DatabaseClient,
  userId: string,
): Promise<{
  notifications: SerializedNotification[];
  unreadCount: number;
}> {
  const [{ period, entitlement }, latestTranscripts] = await Promise.all([
    getOrCreateCurrentUsagePeriod(db, userId),
    db
      .select({ id: transcripts.id })
      .from(transcripts)
      .where(eq(transcripts.userId, userId))
      .limit(1),
  ]);
  const remainingSeconds = Math.max(0, period.allocatedSeconds - period.consumedSeconds);
  const usage = {
    ...entitlement,
    remainingSeconds,
    remainingMinutes: Math.floor(remainingSeconds / 60),
    monthlyAllowanceMinutes: entitlement.monthlyMinutes,
  };

  const now = new Date();
  const monthKey = now.toISOString().slice(0, 7);

  const seeds: Array<{
    userId: string;
    sourceKey: string;
    category: string;
    title: string;
    body: string;
    actionRoute: string | null;
  }> = [
    {
      userId,
      sourceKey: "welcome_setup",
      category: "setup",
      title: "Get started with dictation",
      body: "Allow microphone access to dictate in Swaram. Automatic insertion in other apps is optional.",
      actionRoute: "/permissions",
    },
  ];

  if (usage.planName !== "Free") {
    seeds.push({
      userId,
      sourceKey: `pro_active_${monthKey}`,
      category: "plan",
      title: `Swaram ${usage.planName} active`,
      body: `You have ${usage.monthlyAllowanceMinutes} monthly minutes and extended transcript history.`,
      actionRoute: "/usage",
    });
  } else {
    seeds.push({
      userId,
      sourceKey: "free_history_policy",
      category: "plan",
      title: "Free plan history limit",
      body: "Free accounts save the 5 most recent transcripts. Upgrade to Pro for 180 min/mo and full history.",
      actionRoute: "/usage",
    });
  }

  if (usage.remainingSeconds <= 180) {
    const minsLeft = Math.max(0, usage.remainingMinutes);
    seeds.push({
      userId,
      sourceKey: `low_quota_${monthKey}`,
      category: "usage",
      title: minsLeft === 0 ? "Monthly quota reached" : "Low monthly minutes",
      body:
        minsLeft === 0
          ? "Your monthly allowance is used up. Check Usage for your current plan."
          : `Only ${minsLeft} min remaining in this billing cycle.`,
      actionRoute: "/subscription",
    });
  }

  if (latestTranscripts.length > 0) {
    seeds.push({
      userId,
      sourceKey: "first_transcript_milestone",
      category: "milestone",
      title: "First dictation saved",
      body: "Your latest spoken notes are saved and ready to copy or review in Transcript history.",
      actionRoute: "/history",
    });
  }

  await db
    .insert(userNotifications)
    .values(seeds)
    .onConflictDoNothing({
      target: [userNotifications.userId, userNotifications.sourceKey],
    });

  const rows = await db
    .select()
    .from(userNotifications)
    .where(
      and(
        eq(userNotifications.userId, userId),
        eq(userNotifications.isDismissed, false),
      ),
    )
    .orderBy(desc(userNotifications.createdAt));

  const notifications: SerializedNotification[] = rows.map((row) => ({
    id: row.id,
    sourceKey: row.sourceKey,
    category: row.category,
    title: row.title,
    body: row.body,
    actionRoute: row.actionRoute,
    isRead: row.isRead,
    createdAt: row.createdAt.toISOString(),
  }));

  return {
    notifications,
    unreadCount: notifications.filter((n) => !n.isRead).length,
  };
}

export async function updateUserNotifications(
  db: DatabaseClient,
  userId: string,
  input: {
    notificationId?: string;
    markAllRead?: boolean;
    dismissRead?: boolean;
  },
): Promise<{
  notifications: SerializedNotification[];
  unreadCount: number;
}> {
  const now = new Date();

  if (input.notificationId) {
    await db
      .update(userNotifications)
      .set({ isRead: true, readAt: now })
      .where(
        and(
          eq(userNotifications.id, input.notificationId),
          eq(userNotifications.userId, userId),
        ),
      );
  } else if (input.markAllRead) {
    await db
      .update(userNotifications)
      .set({ isRead: true, readAt: now })
      .where(
        and(
          eq(userNotifications.userId, userId),
          eq(userNotifications.isRead, false),
        ),
      );
  }

  if (input.dismissRead) {
    await db
      .update(userNotifications)
      .set({ isDismissed: true })
      .where(
        and(
          eq(userNotifications.userId, userId),
          eq(userNotifications.isRead, true),
        ),
      );
  }

  const rows = await db
    .select()
    .from(userNotifications)
    .where(
      and(
        eq(userNotifications.userId, userId),
        sql`${userNotifications.isDismissed} = false`,
      ),
    )
    .orderBy(desc(userNotifications.createdAt));

  const notifications: SerializedNotification[] = rows.map((row) => ({
    id: row.id,
    sourceKey: row.sourceKey,
    category: row.category,
    title: row.title,
    body: row.body,
    actionRoute: row.actionRoute,
    isRead: row.isRead,
    createdAt: row.createdAt.toISOString(),
  }));

  return {
    notifications,
    unreadCount: notifications.filter((n) => !n.isRead).length,
  };
}
