import { refreshPlayEntitlements } from "@/lib/services/subscription.service";
import { desc, eq, sql } from "drizzle-orm";
import { NextResponse } from "next/server";
import { requireAuth } from "@/lib/auth/session";
import { getDb } from "@/lib/database/client";
import { transcriptionJobs, transcripts } from "@/lib/database/schema";
import { handleApiError } from "@/lib/errors/api-error";
import {
  FREE_TRANSCRIPT_HISTORY_LIMIT,
  pruneFreeTierTranscripts,
} from "@/lib/services/transcription.service";
import { getActiveEntitlement } from "@/lib/services/usage.service";
import { getPlanConfig } from "@/lib/utils/env";
import { historyQuerySchema } from "@/lib/validation/schemas";

export async function GET(request: Request) {
  try {
    const auth = await requireAuth(request);
    const { searchParams } = new URL(request.url);
    const { page, limit } = historyQuerySchema.parse({
      page: searchParams.get("page") ?? undefined,
      limit: searchParams.get("limit") ?? undefined,
    });

    await refreshPlayEntitlements(auth.userId);
    const db = getDb();
    const entitlement = await getActiveEntitlement(db, auth.userId);
    const planConfig = getPlanConfig();
    const isPro = planConfig.paidProductIds.includes(entitlement.productId);

    if (!isPro) {
      await pruneFreeTierTranscripts(db, auth.userId, FREE_TRANSCRIPT_HISTORY_LIMIT);
    }

    const effectiveLimit = isPro
      ? limit
      : Math.min(limit, FREE_TRANSCRIPT_HISTORY_LIMIT);
    const offset = (page - 1) * effectiveLimit;

    const [rows, [countRow]] = await Promise.all([
      !isPro && offset >= FREE_TRANSCRIPT_HISTORY_LIMIT
        ? []
        : db
            .select({
              id: transcripts.id,
              jobId: transcripts.jobId,
              transcriptText: transcripts.transcriptText,
              detectedLanguage: transcripts.detectedLanguage,
              confidence: transcripts.confidence,
              audioDurationSeconds: transcriptionJobs.audioDurationSeconds,
              language: transcriptionJobs.language,
              createdAt: transcripts.createdAt,
            })
            .from(transcripts)
            .innerJoin(transcriptionJobs, eq(transcripts.jobId, transcriptionJobs.id))
            .where(eq(transcripts.userId, auth.userId))
            .orderBy(desc(transcripts.createdAt), desc(transcripts.id))
            .limit(effectiveLimit)
            .offset(offset),

      db
        .select({ count: sql<number>`count(*)::int` })
        .from(transcripts)
        .where(eq(transcripts.userId, auth.userId)),
    ]);

    const total = isPro
      ? (countRow?.count ?? 0)
      : Math.min(countRow?.count ?? 0, FREE_TRANSCRIPT_HISTORY_LIMIT);

    return NextResponse.json({
      items: rows.map((row) => ({
        id: row.id,
        jobId: row.jobId,
        transcriptText: row.transcriptText,
        detectedLanguage: row.detectedLanguage,
        confidence: row.confidence,
        audioDurationSeconds: row.audioDurationSeconds ?? 0,
        language: row.language,
        createdAt: row.createdAt.toISOString(),
      })),
      retention: {
        planName: entitlement.planName,
        maxStoredTranscripts: isPro ? null : FREE_TRANSCRIPT_HISTORY_LIMIT,
      },
      pagination: {
        page,
        limit: effectiveLimit,
        total,
        totalPages: Math.max(1, Math.ceil(total / effectiveLimit)),
      },
    });
  } catch (error) {
    return handleApiError(error);
  }
}

export async function DELETE(request: Request) {
  try {
    const auth = await requireAuth(request);
    const db = getDb();

    const deleted = await db
      .delete(transcripts)
      .where(eq(transcripts.userId, auth.userId))
      .returning({ id: transcripts.id });

    return NextResponse.json({
      deletedCount: deleted.length,
    });
  } catch (error) {
    return handleApiError(error);
  }
}
