import { and, eq, gte, sql } from "drizzle-orm";
import type {
  AnyDatabaseClient,
  DatabaseClient,
  TransactionalDatabaseClient,
} from "@/lib/database/client";
import {
  transcriptionJobs,
  transcripts,
  usageLedger,
  usagePeriods,
  userPreferences,
} from "@/lib/database/schema";
import {
  buildDeepgramUploadConfig,
  grantDeepgramTemporaryToken,
  verifyDeepgramRequestDuration,
} from "@/lib/deepgram/service";
import {
  type RecognitionMode,
  type WritingStyle,
} from "@/lib/language/capabilities";
import {
  BadRequestError,
  ForbiddenError,
  InsufficientUsageError,
  NotFoundError,
} from "@/lib/errors/api-error";
import { getPlanConfig } from "@/lib/utils/env";
import {
  calculateChargeableSeconds,
  getActiveEntitlement,
  getOrCreateCurrentUsagePeriod,
} from "./usage.service";

export const FREE_TRANSCRIPT_HISTORY_LIMIT = 5;

/**
 * Permanently deletes transcript rows beyond [keepCount] (newest first) for Free accounts.
 * Usage ledger & transcription jobs remain untouched so monthly billing stays accurate.
 */
export async function pruneFreeTierTranscripts(
  db: AnyDatabaseClient,
  userId: string,
  keepCount = FREE_TRANSCRIPT_HISTORY_LIMIT,
): Promise<number> {
  if (!Number.isInteger(keepCount) || keepCount < 0) {
    throw new RangeError("keepCount must be a nonnegative integer");
  }
  // Prune and count inside Postgres; do not transfer the user's entire history
  // or build a potentially enormous list of query parameters in JavaScript.
  const result = await db.execute(sql`
    with deleted as (
      delete from ${transcripts}
      where ${transcripts.userId} = ${userId}
        and ${transcripts.id} in (
          select ${transcripts.id} from ${transcripts}
          where ${transcripts.userId} = ${userId}
          order by ${transcripts.createdAt} desc, ${transcripts.id} desc
          offset ${keepCount}
        )
      returning 1
    )
    select count(*)::int as count from deleted
  `);
  return Number(result.rows[0]?.count ?? 0);
}

const FREE_MAX_RECORDING_SECONDS = 120; // Free tier max 2 minutes per recording
const PRO_MAX_RECORDING_SECONDS = 10_800; // Pro tier: continuous recording up to full 180-min allowance

export async function authorizeTranscriptionJob(
  db: DatabaseClient,
  userId: string,
  input: {
    recognitionMode?: RecognitionMode;
    language?: string | null;
    preferredLanguage?: string | null;
    preferredLanguageHints?: string[];
    writingStyle?: WritingStyle;
    codeSwitchEnglish?: boolean;
    indianEnglishAccent?: boolean;
    customKeyterms?: string[];
    autoPunctuation?: boolean;
    estimatedDurationSeconds?: number;
  },
) {
  const [{ period, entitlement }, prefRows] = await Promise.all([
    getOrCreateCurrentUsagePeriod(db, userId),
    db
      .select()
      .from(userPreferences)
      .where(eq(userPreferences.userId, userId))
      .limit(1),
  ]);
  const remainingSeconds = Math.max(0, period.allocatedSeconds - period.consumedSeconds);

  if (remainingSeconds <= 0) {
    throw new InsufficientUsageError(0);
  }

  const [prefs] = prefRows;

  const planConfig = getPlanConfig();
  const planRecordingCap =
    planConfig.paidProductIds.includes(entitlement.productId)
      ? PRO_MAX_RECORDING_SECONDS
      : FREE_MAX_RECORDING_SECONDS;

  const requestedCap = input.estimatedDurationSeconds ?? planRecordingCap;
  const maxAuthorizedSeconds = Math.max(
    1,
    Math.min(remainingSeconds, requestedCap, planRecordingCap),
  );

  const rawLang =
    input.preferredLanguage !== undefined
      ? input.preferredLanguage
      : input.language !== undefined
        ? input.language
        : prefs?.preferredLanguage;

  const recognitionMode: RecognitionMode =
    input.recognitionMode ??
    (rawLang === "multi"
      ? "auto"
      : prefs?.recognitionMode === "auto" && rawLang == null
        ? "auto"
        : "fixed");

  const effectiveLang =
    recognitionMode === "fixed"
      ? (rawLang && rawLang !== "multi" ? rawLang : "en")
      : rawLang;

  const preferredHints =
    input.preferredLanguageHints ??
    (input.recognitionMode === "auto" || input.language === "multi" || input.preferredLanguage === "multi"
      ? [] : prefs?.preferredLanguageHints ?? []);
  const autoPunctuation = input.autoPunctuation ?? prefs?.autoPunctuation ?? true;

  const uploadConfig = buildDeepgramUploadConfig({
    recognitionMode,
    language: effectiveLang,
    preferredLanguageHints: preferredHints,
    autoPunctuation,
    codeSwitchEnglish: input.codeSwitchEnglish,
    indianEnglishAccent: input.indianEnglishAccent,
    customKeyterms: input.customKeyterms,
  });

  // Issue a short-lived token only after checking quota and validating the configuration.
  const grant = await grantDeepgramTemporaryToken();
  const [job] = await db
    .insert(transcriptionJobs)
    .values({
      userId,
      status: "authorized",
      maxAuthorizedSeconds,
      language: uploadConfig.language,
    })
    .returning();

  if (!job) {
    throw new Error("Failed to create transcription job");
  }

  return {
    jobId: job.id,
    uploadUrl: uploadConfig.uploadUrl,
    accessToken: grant.accessToken,
    expiresIn: grant.expiresIn,
    maxDurationSeconds: maxAuthorizedSeconds,
    model: uploadConfig.model,
    recognitionMode: uploadConfig.recognitionMode,
    language: uploadConfig.language,
    deepgramLanguage: uploadConfig.deepgramLanguage,
    languageHints: uploadConfig.languageHints,
    excludedHints: uploadConfig.excludedHints,
    codeSwitchActive: uploadConfig.codeSwitchActive,
    keytermsCount: uploadConfig.keyterms.length,
    writingStyle:
      input.writingStyle ??
      (prefs?.writingStyle === "romanized" ? "romanized" : "native"),
  };
}

export async function completeTranscriptionJob(
  txDb: TransactionalDatabaseClient,
  userId: string,
  input: {
    jobId: string;
    status: "completed" | "failed";
    transcriptText?: string;
    detectedLanguage?: string;
    confidence?: number;
    audioDurationSeconds?: number;
    deepgramRequestId?: string;
    errorCode?: string;
  },
) {
  let verifiedDuration: number | null = null;
  if (input.status === "completed" && input.deepgramRequestId) {
    const verification = await verifyDeepgramRequestDuration(input.deepgramRequestId);
    if (verification) {
      verifiedDuration = verification.verifiedDurationSeconds;
    }
  }

  return txDb.transaction(async (tx) => {
    const [job] = await tx
      .select()
      .from(transcriptionJobs)
      .where(eq(transcriptionJobs.id, input.jobId))
      .for("update")
      .limit(1);

    if (!job) {
      throw new NotFoundError("Transcription job not found", "JOB_NOT_FOUND");
    }

    if (job.userId !== userId) {
      throw new ForbiddenError("You do not own this transcription job", "JOB_FORBIDDEN");
    }

    // Idempotent completion: if already finalized, return existing state without re-charging.
    if (job.status === "completed" || job.status === "failed") {
      const [existingTranscript] = await tx
        .select()
        .from(transcripts)
        .where(eq(transcripts.jobId, job.id))
        .limit(1);

      return {
        jobId: job.id,
        status: job.status,
        chargedSeconds: job.audioDurationSeconds ?? 0,
        alreadyProcessed: true,
        transcript: existingTranscript
          ? {
              id: existingTranscript.id,
              text: existingTranscript.transcriptText,
              detectedLanguage: existingTranscript.detectedLanguage,
              confidence: existingTranscript.confidence,
            }
          : null,
      };
    }

    const now = new Date();

    if (input.status === "failed") {
      await tx
        .update(transcriptionJobs)
        .set({
          status: "failed",
          errorCode: input.errorCode ?? "TRANSCRIPTION_FAILED",
          deepgramRequestId: input.deepgramRequestId ?? null,
          completedAt: now,
        })
        .where(eq(transcriptionJobs.id, job.id));

      return {
        jobId: job.id,
        status: "failed",
        chargedSeconds: 0,
        alreadyProcessed: false,
        transcript: null,
      };
    }

    const transcriptText = (input.transcriptText ?? "").trim();
    const rawDuration = verifiedDuration ?? input.audioDurationSeconds ?? 0;
    const chargedSeconds = calculateChargeableSeconds(
      rawDuration,
      job.maxAuthorizedSeconds,
    );

    if (input.status === "completed" && !input.deepgramRequestId && rawDuration <= 0) {
      throw new BadRequestError(
        "Completed transcription must include duration or Deepgram request ID",
        "MISSING_TRANSCRIPTION_METADATA",
      );
    }

    if (chargedSeconds > 0) {
      const { period } = await getOrCreateCurrentUsagePeriod(tx, userId);
      const updatedPeriods = await tx
        .update(usagePeriods)
        .set({
          consumedSeconds: sql`${usagePeriods.consumedSeconds} + ${chargedSeconds}`,
          updatedAt: now,
        })
        .where(
          and(
            eq(usagePeriods.userId, userId),
            eq(usagePeriods.id, period.id),
            gte(usagePeriods.allocatedSeconds, sql`${usagePeriods.consumedSeconds} + ${chargedSeconds}`),
          ),
        )
        .returning();

      if (updatedPeriods.length === 0) {
        throw new InsufficientUsageError(0);
      }

      await tx
        .insert(usageLedger)
        .values({
          userId,
          jobId: job.id,
          secondsCharged: chargedSeconds,
          entryType: "transcription_debit",
        })
        .onConflictDoNothing();
    }

    const [prefs] = await tx
      .select({ historyEnabled: userPreferences.historyEnabled })
      .from(userPreferences)
      .where(eq(userPreferences.userId, userId))
      .limit(1);

    const historyEnabled = prefs?.historyEnabled ?? true;
    let savedTranscript: {
      id: string;
      transcriptText: string;
      detectedLanguage: string | null;
      confidence: number | null;
    } | null = null;

    if (historyEnabled) {
      const [inserted] = await tx
        .insert(transcripts)
        .values({
          userId,
          jobId: job.id,
          transcriptText,
          detectedLanguage: input.detectedLanguage ?? null,
          confidence: input.confidence ?? null,
        })
        .onConflictDoNothing({ target: transcripts.jobId })
        .returning();
      savedTranscript = inserted ?? null;

      const entitlement = await getActiveEntitlement(tx, userId);
      const planConfig = getPlanConfig();
      if (!planConfig.paidProductIds.includes(entitlement.productId)) {
        await pruneFreeTierTranscripts(tx, userId, FREE_TRANSCRIPT_HISTORY_LIMIT);
      }
    }

    await tx
      .update(transcriptionJobs)
      .set({
        status: "completed",
        audioDurationSeconds: chargedSeconds,
        deepgramRequestId: input.deepgramRequestId ?? null,
        completedAt: now,
      })
      .where(eq(transcriptionJobs.id, job.id));

    return {
      jobId: job.id,
      status: "completed",
      chargedSeconds,
      alreadyProcessed: false,
      transcript: savedTranscript
        ? {
            id: savedTranscript.id,
            text: savedTranscript.transcriptText,
            detectedLanguage: savedTranscript.detectedLanguage,
            confidence: savedTranscript.confidence,
          }
        : {
            id: job.id,
            text: transcriptText,
            detectedLanguage: input.detectedLanguage ?? null,
            confidence: input.confidence ?? null,
          },
    };
  });
}
