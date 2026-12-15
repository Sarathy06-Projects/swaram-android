import { and, eq } from "drizzle-orm";
import { NextResponse } from "next/server";
import { requireAuth } from "@/lib/auth/session";
import { getDb } from "@/lib/database/client";
import { transcriptionJobs, transcripts } from "@/lib/database/schema";
import { BadRequestError, handleApiError, NotFoundError } from "@/lib/errors/api-error";
import { updateTranscriptSchema } from "@/lib/validation/schemas";

const UUID_REGEX =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

function assertValidId(id: string): string {
  if (!UUID_REGEX.test(id)) {
    throw new BadRequestError("Invalid transcript ID", "INVALID_ID");
  }
  return id;
}

export async function GET(
  request: Request,
  context: { params: Promise<{ id: string }> },
) {
  try {
    const auth = await requireAuth(request);
    const { id } = await context.params;
    const transcriptId = assertValidId(id);

    const db = getDb();
    const [row] = await db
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
      .where(and(eq(transcripts.id, transcriptId), eq(transcripts.userId, auth.userId)))
      .limit(1);

    if (!row) {
      throw new NotFoundError("Transcript not found", "TRANSCRIPT_NOT_FOUND");
    }

    return NextResponse.json({
      id: row.id,
      jobId: row.jobId,
      transcriptText: row.transcriptText,
      detectedLanguage: row.detectedLanguage,
      confidence: row.confidence,
      audioDurationSeconds: row.audioDurationSeconds ?? 0,
      language: row.language,
      createdAt: row.createdAt.toISOString(),
    });
  } catch (error) {
    return handleApiError(error);
  }
}

export async function PATCH(
  request: Request,
  context: { params: Promise<{ id: string }> },
) {
  try {
    const auth = await requireAuth(request);
    const { id } = await context.params;
    const transcriptId = assertValidId(id);

    const body = await request.json();
    const { transcriptText } = updateTranscriptSchema.parse(body);

    const db = getDb();
    const [updated] = await db
      .update(transcripts)
      .set({ transcriptText })
      .where(and(eq(transcripts.id, transcriptId), eq(transcripts.userId, auth.userId)))
      .returning();

    if (!updated) {
      throw new NotFoundError("Transcript not found", "TRANSCRIPT_NOT_FOUND");
    }

    return NextResponse.json({
      id: updated.id,
      jobId: updated.jobId,
      transcriptText: updated.transcriptText,
      detectedLanguage: updated.detectedLanguage,
      confidence: updated.confidence,
      createdAt: updated.createdAt.toISOString(),
    });
  } catch (error) {
    return handleApiError(error);
  }
}

export async function DELETE(
  request: Request,
  context: { params: Promise<{ id: string }> },
) {
  try {
    const auth = await requireAuth(request);
    const { id } = await context.params;
    const transcriptId = assertValidId(id);

    const db = getDb();
    const deleted = await db
      .delete(transcripts)
      .where(and(eq(transcripts.id, transcriptId), eq(transcripts.userId, auth.userId)))
      .returning({ id: transcripts.id });

    if (deleted.length === 0) {
      throw new NotFoundError("Transcript not found", "TRANSCRIPT_NOT_FOUND");
    }

    return NextResponse.json({ deleted: true });
  } catch (error) {
    return handleApiError(error);
  }
}
