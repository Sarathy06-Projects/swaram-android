import { eq } from "drizzle-orm";
import { NextResponse } from "next/server";
import { requireAuth } from "@/lib/auth/session";
import { getDb } from "@/lib/database/client";
import { userPreferences, users } from "@/lib/database/schema";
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

    const [[user], [preferences]] = await Promise.all([
      db
        .select()
        .from(users)
        .where(eq(users.id, auth.userId))
        .limit(1),

      db
        .select()
        .from(userPreferences)
        .where(eq(userPreferences.userId, auth.userId))
        .limit(1),
    ]);

    if (!user) {
      throw new NotFoundError("User not found", "USER_NOT_FOUND");
    }

    return NextResponse.json({
      user: {
        id: user.id,
        email: user.email,
        displayName: user.displayName,
        avatarUrl: user.avatarUrl,
        createdAt: user.createdAt.toISOString(),
      },
      preferences: preferences ? serializePreferences(preferences) : null,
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

export async function DELETE(request: Request) {
  try {
    const auth = await requireAuth(request);
    const db = getDb();

    const deleted = await db
      .delete(users)
      .where(eq(users.id, auth.userId))
      .returning({ id: users.id });

    if (deleted.length === 0) {
      throw new NotFoundError("User not found", "USER_NOT_FOUND");
    }

    return NextResponse.json({ deleted: true });
  } catch (error) {
    return handleApiError(error);
  }
}
