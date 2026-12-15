import { eq } from "drizzle-orm";
import { NextResponse } from "next/server";
import { requireAuth } from "@/lib/auth/session";
import { getDb } from "@/lib/database/client";
import { userPreferences, users } from "@/lib/database/schema";
import { handleApiError, NotFoundError } from "@/lib/errors/api-error";
import { updatePreferencesSchema } from "@/lib/validation/schemas";

export async function GET(request: Request) {
  try {
    const auth = await requireAuth(request);
    const db = getDb();

    const [user] = await db
      .select()
      .from(users)
      .where(eq(users.id, auth.userId))
      .limit(1);

    if (!user) {
      throw new NotFoundError("User not found", "USER_NOT_FOUND");
    }

    const [preferences] = await db
      .select()
      .from(userPreferences)
      .where(eq(userPreferences.userId, user.id))
      .limit(1);

    return NextResponse.json({
      user: {
        id: user.id,
        email: user.email,
        displayName: user.displayName,
        avatarUrl: user.avatarUrl,
        createdAt: user.createdAt.toISOString(),
      },
      preferences: preferences
        ? {
            preferredLanguage: preferences.preferredLanguage,
            transcriptionLanguageMode: preferences.transcriptionLanguageMode,
            autoPunctuation: preferences.autoPunctuation,
            autoCapitalization: preferences.autoCapitalization,
            historyEnabled: preferences.historyEnabled,
            hapticFeedback: preferences.hapticFeedback,
            floatingEnabled: preferences.floatingEnabled,
          }
        : null,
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
    const now = new Date();

    const [updated] = await db
      .update(userPreferences)
      .set({
        ...(input.preferredLanguage !== undefined
          ? { preferredLanguage: input.preferredLanguage }
          : {}),
        ...(input.transcriptionLanguageMode !== undefined
          ? { transcriptionLanguageMode: input.transcriptionLanguageMode }
          : {}),
        ...(input.autoPunctuation !== undefined
          ? { autoPunctuation: input.autoPunctuation }
          : {}),
        ...(input.autoCapitalization !== undefined
          ? { autoCapitalization: input.autoCapitalization }
          : {}),
        ...(input.historyEnabled !== undefined
          ? { historyEnabled: input.historyEnabled }
          : {}),
        ...(input.hapticFeedback !== undefined
          ? { hapticFeedback: input.hapticFeedback }
          : {}),
        ...(input.floatingEnabled !== undefined
          ? { floatingEnabled: input.floatingEnabled }
          : {}),
        updatedAt: now,
      })
      .where(eq(userPreferences.userId, auth.userId))
      .returning();

    if (!updated) {
      throw new NotFoundError("User preferences not found", "PREFERENCES_NOT_FOUND");
    }

    return NextResponse.json({
      preferences: {
        preferredLanguage: updated.preferredLanguage,
        transcriptionLanguageMode: updated.transcriptionLanguageMode,
        autoPunctuation: updated.autoPunctuation,
        autoCapitalization: updated.autoCapitalization,
        historyEnabled: updated.historyEnabled,
        hapticFeedback: updated.hapticFeedback,
        floatingEnabled: updated.floatingEnabled,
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
