import { sql } from "drizzle-orm";
import {
  boolean,
  check,
  index,
  integer,
  jsonb,
  pgTable,
  real,
  text,
  timestamp,
  uniqueIndex,
  uuid,
} from "drizzle-orm/pg-core";

export const users = pgTable(
  "users",
  {
    id: uuid("id").defaultRandom().primaryKey(),
    googleSubject: text("google_subject").notNull(),
    email: text("email").notNull(),
    displayName: text("display_name"),
    avatarUrl: text("avatar_url"),
    createdAt: timestamp("created_at", { withTimezone: true }).defaultNow().notNull(),
    updatedAt: timestamp("updated_at", { withTimezone: true }).defaultNow().notNull(),
  },
  (table) => [
    uniqueIndex("users_google_subject_uidx").on(table.googleSubject),
    index("users_email_idx").on(table.email),
  ],
);

export const userPreferences = pgTable(
  "user_preferences",
  {
    id: uuid("id").defaultRandom().primaryKey(),
    userId: uuid("user_id")
      .notNull()
      .references(() => users.id, { onDelete: "cascade" }),
    recognitionMode: text("recognition_mode").notNull().default("auto"),
    preferredLanguage: text("preferred_language").notNull().default("multi"),
    writingStyle: text("writing_style").notNull().default("native"),
    perLanguageWritingPreferences: jsonb("per_language_writing_preferences")
      .$type<Record<string, "native" | "romanized">>()
      .notNull()
      .default({ ta: "native", te: "native", kn: "native", ml: "native", hi: "native" }),
    preferredLanguageHints: jsonb("preferred_language_hints")
      .$type<string[]>()
      .notNull()
      .default(["en"]),
    settingsUpdatedAt: timestamp("settings_updated_at", { withTimezone: true })
      .defaultNow()
      .notNull(),
    transcriptionLanguageMode: text("transcription_language_mode")
      .notNull()
      .default("multilingual"),
    autoPunctuation: boolean("auto_punctuation").notNull().default(true),
    autoCapitalization: boolean("auto_capitalization").notNull().default(true),
    historyEnabled: boolean("history_enabled").notNull().default(true),
    hapticFeedback: boolean("haptic_feedback").notNull().default(true),
    floatingEnabled: boolean("floating_enabled").notNull().default(false),
    createdAt: timestamp("created_at", { withTimezone: true }).defaultNow().notNull(),
    updatedAt: timestamp("updated_at", { withTimezone: true }).defaultNow().notNull(),
  },
  (table) => [uniqueIndex("user_preferences_user_id_uidx").on(table.userId)],
);

export const subscriptionProducts = pgTable(
  "subscription_products",
  {
    id: uuid("id").defaultRandom().primaryKey(),
    productId: text("product_id").notNull().unique(),
    planName: text("plan_name").notNull(),
    monthlyMinutes: integer("monthly_minutes").notNull(),
    billingPeriod: text("billing_period").notNull(),
    isActive: boolean("is_active").notNull().default(true),
  },
  (table) => [
    check("subscription_products_monthly_minutes_nonneg", sql`${table.monthlyMinutes} >= 0`),
  ],
);

export const subscriptions = pgTable(
  "subscriptions",
  {
    id: uuid("id").defaultRandom().primaryKey(),
    userId: uuid("user_id")
      .notNull()
      .references(() => users.id, { onDelete: "cascade" }),
    productId: text("product_id")
      .notNull()
      .references(() => subscriptionProducts.productId),
    purchaseToken: text("purchase_token").notNull(),
    orderId: text("order_id"),
    status: text("status").notNull(),
    startedAt: timestamp("started_at", { withTimezone: true }).notNull(),
    expiresAt: timestamp("expires_at", { withTimezone: true }).notNull(),
    createdAt: timestamp("created_at", { withTimezone: true }).defaultNow().notNull(),
    updatedAt: timestamp("updated_at", { withTimezone: true }).defaultNow().notNull(),
  },
  (table) => [
    uniqueIndex("subscriptions_purchase_token_uidx").on(table.purchaseToken),
    index("subscriptions_user_id_status_idx").on(table.userId, table.status),
  ],
);

export const usagePeriods = pgTable(
  "usage_periods",
  {
    id: uuid("id").defaultRandom().primaryKey(),
    userId: uuid("user_id")
      .notNull()
      .references(() => users.id, { onDelete: "cascade" }),
    periodStart: timestamp("period_start", { withTimezone: true }).notNull(),
    periodEnd: timestamp("period_end", { withTimezone: true }).notNull(),
    allocatedSeconds: integer("allocated_seconds").notNull(),
    consumedSeconds: integer("consumed_seconds").notNull().default(0),
    createdAt: timestamp("created_at", { withTimezone: true }).defaultNow().notNull(),
    updatedAt: timestamp("updated_at", { withTimezone: true }).defaultNow().notNull(),
  },
  (table) => [
    uniqueIndex("usage_periods_user_period_uidx").on(
      table.userId,
      table.periodStart,
      table.periodEnd,
    ),
    index("usage_periods_user_end_idx").on(table.userId, table.periodEnd),
    check("usage_periods_allocated_nonneg", sql`${table.allocatedSeconds} >= 0`),
    check("usage_periods_consumed_nonneg", sql`${table.consumedSeconds} >= 0`),
    check(
      "usage_periods_consumed_lte_allocated",
      sql`${table.consumedSeconds} <= ${table.allocatedSeconds}`,
    ),
  ],
);

export const transcriptionJobs = pgTable(
  "transcription_jobs",
  {
    id: uuid("id").defaultRandom().primaryKey(),
    userId: uuid("user_id")
      .notNull()
      .references(() => users.id, { onDelete: "cascade" }),
    status: text("status").notNull(),
    audioDurationSeconds: integer("audio_duration_seconds"),
    maxAuthorizedSeconds: integer("max_authorized_seconds").notNull(),
    language: text("language").notNull().default("multi"),
    deepgramRequestId: text("deepgram_request_id"),
    errorCode: text("error_code"),
    createdAt: timestamp("created_at", { withTimezone: true }).defaultNow().notNull(),
    completedAt: timestamp("completed_at", { withTimezone: true }),
  },
  (table) => [
    index("transcription_jobs_user_created_idx").on(table.userId, table.createdAt),
    index("transcription_jobs_status_idx").on(table.status),
    uniqueIndex("transcription_jobs_dg_request_uidx").on(table.deepgramRequestId),
  ],
);

export const transcripts = pgTable(
  "transcripts",
  {
    id: uuid("id").defaultRandom().primaryKey(),
    userId: uuid("user_id")
      .notNull()
      .references(() => users.id, { onDelete: "cascade" }),
    jobId: uuid("job_id")
      .notNull()
      .references(() => transcriptionJobs.id, { onDelete: "cascade" }),
    transcriptText: text("transcript_text").notNull(),
    detectedLanguage: text("detected_language"),
    confidence: real("confidence"),
    createdAt: timestamp("created_at", { withTimezone: true }).defaultNow().notNull(),
  },
  (table) => [
    uniqueIndex("transcripts_job_id_uidx").on(table.jobId),
    index("transcripts_user_created_idx").on(table.userId, table.createdAt),
  ],
);

export const usageLedger = pgTable(
  "usage_ledger",
  {
    id: uuid("id").defaultRandom().primaryKey(),
    userId: uuid("user_id")
      .notNull()
      .references(() => users.id, { onDelete: "cascade" }),
    jobId: uuid("job_id").references(() => transcriptionJobs.id, { onDelete: "set null" }),
    secondsCharged: integer("seconds_charged").notNull(),
    entryType: text("entry_type").notNull(),
    createdAt: timestamp("created_at", { withTimezone: true }).defaultNow().notNull(),
  },
  (table) => [
    uniqueIndex("usage_ledger_job_type_uidx").on(table.jobId, table.entryType),
    index("usage_ledger_user_created_idx").on(table.userId, table.createdAt),
  ],
);

export const userNotifications = pgTable(
  "user_notifications",
  {
    id: uuid("id").defaultRandom().primaryKey(),
    userId: uuid("user_id")
      .notNull()
      .references(() => users.id, { onDelete: "cascade" }),
    sourceKey: text("source_key").notNull(),
    category: text("category").notNull().default("system"),
    title: text("title").notNull(),
    body: text("body").notNull(),
    actionRoute: text("action_route"),
    isRead: boolean("is_read").notNull().default(false),
    isDismissed: boolean("is_dismissed").notNull().default(false),
    createdAt: timestamp("created_at", { withTimezone: true }).defaultNow().notNull(),
    readAt: timestamp("read_at", { withTimezone: true }),
  },
  (table) => [
    uniqueIndex("user_notifications_user_source_uidx").on(
      table.userId,
      table.sourceKey,
    ),
    index("user_notifications_user_created_idx").on(
      table.userId,
      table.createdAt,
    ),
  ],
);

export type User = typeof users.$inferSelect;
export type NewUser = typeof users.$inferInsert;
export type UserPreference = typeof userPreferences.$inferSelect;
export type SubscriptionProduct = typeof subscriptionProducts.$inferSelect;
export type Subscription = typeof subscriptions.$inferSelect;
export type UsagePeriod = typeof usagePeriods.$inferSelect;
export type TranscriptionJob = typeof transcriptionJobs.$inferSelect;
export type Transcript = typeof transcripts.$inferSelect;
export type UsageLedgerEntry = typeof usageLedger.$inferSelect;
export type UserNotification = typeof userNotifications.$inferSelect;
