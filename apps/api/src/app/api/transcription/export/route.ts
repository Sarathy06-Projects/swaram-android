import { and, eq } from "drizzle-orm";
import { NextResponse } from "next/server";
import { z } from "zod";
import { requireAuth } from "@/lib/auth/session";
import { getDb } from "@/lib/database/client";
import { transcripts } from "@/lib/database/schema";
import { handleApiError, NotFoundError } from "@/lib/errors/api-error";
import {
  getTranscriptExportSignedUrl,
  putTranscriptExport,
} from "@/lib/neon/storage";

const exportSchema = z.object({
  jobId: z.string().uuid("Invalid jobId"),
});

export async function POST(request: Request) {
  try {
    const auth = await requireAuth(request);
    const body = await request.json();
    const { jobId } = exportSchema.parse(body);

    const db = getDb();
    const [row] = await db
      .select()
      .from(transcripts)
      .where(
        and(eq(transcripts.jobId, jobId), eq(transcripts.userId, auth.userId)),
      )
      .limit(1);

    if (!row) {
      throw new NotFoundError("Transcript not found", "TRANSCRIPT_NOT_FOUND");
    }

    const uploaded = await putTranscriptExport({
      userId: auth.userId,
      jobId,
      content: row.transcriptText,
    });
    const downloadUrl = await getTranscriptExportSignedUrl(uploaded.key, 3600);

    return NextResponse.json({
      bucket: uploaded.bucket,
      key: uploaded.key,
      downloadUrl,
      expiresInSeconds: 3600,
    });
  } catch (error) {
    return handleApiError(error);
  }
}
