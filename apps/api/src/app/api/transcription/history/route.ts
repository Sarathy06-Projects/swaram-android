import { desc, eq, sql } from "drizzle-orm";
import { NextResponse } from "next/server";
import { requireAuth } from "@/lib/auth/session";
import { getDb } from "@/lib/database/client";
import { transcriptionJobs, transcripts } from "@/lib/database/schema";
import { handleApiError } from "@/lib/errors/api-error";
import { historyQuerySchema } from "@/lib/validation/schemas";

export async function GET(request: Request) {
  try {
    const auth = await requireAuth(request);
    const { searchParams } = new URL(request.url);
    const { page, limit } = historyQuerySchema.parse({
      page: searchParams.get("page") ?? undefined,
      limit: searchParams.get("limit") ?? undefined,
    });

    const db = getDb();
    const offset = (page - 1) * limit;

    const rows = await db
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
      .orderBy(desc(transcripts.createdAt))
      .limit(limit)
      .offset(offset);

    const [countRow] = await db
      .select({ count: sql<number>`count(*)::int` })
      .from(transcripts)
      .where(eq(transcripts.userId, auth.userId));

    const total = countRow?.count ?? 0;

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
      pagination: {
        page,
        limit,
        total,
        totalPages: Math.max(1, Math.ceil(total / limit)),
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
