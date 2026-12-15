import { eq } from "drizzle-orm";
import { NextResponse } from "next/server";
import { requireAuth } from "@/lib/auth/session";
import { getDb } from "@/lib/database/client";
import { userPreferences } from "@/lib/database/schema";
import { handleApiError, NotFoundError } from "@/lib/errors/api-error";
import {
  serializePreferences,
  updateUserSpeechPreferences,
} from "@/lib/services/preferences.service";
import { updatePreferencesSchema } from "@/lib/validation/schemas";

export async function GET(request: Request) {
  try {
    const auth = await requireAuth(request);
    const db = getDb();

    const [preferences] = await db
      .select()
      .from(userPreferences)
      .where(eq(userPreferences.userId, auth.userId))
      .limit(1);

    if (!preferences) {
      throw new NotFoundError("User preferences not found", "PREFERENCES_NOT_FOUND");
    }

    return NextResponse.json({
      preferences: serializePreferences(preferences),
    });
  } catch (error) {
    return handleApiError(error);
  }
}

export async function PATCH(request: Request) {
  try {
    const auth = await requireAuth(request);
    const body = await request.json();
    const input = updatePreferencesSchema.parse(body);

    const db = getDb();
    const preferences = await updateUserSpeechPreferences(db, auth.userId, input);

    return NextResponse.json({ preferences });
  } catch (error) {
    return handleApiError(error);
  }
}
