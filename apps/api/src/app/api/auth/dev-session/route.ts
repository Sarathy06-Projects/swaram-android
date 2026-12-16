import { eq } from "drizzle-orm";
import { NextResponse } from "next/server";
import { issueSessionToken } from "@/lib/auth/session";
import { getDb } from "@/lib/database/client";
import { userPreferences, users } from "@/lib/database/schema";
import { ForbiddenError, handleApiError } from "@/lib/errors/api-error";
import { getOrCreateCurrentUsagePeriod } from "@/lib/services/usage.service";

/**
 * Strictly local-development-only endpoint allowing USB mobile testing against
 * real Neon PostgreSQL + Deepgram Nova-3 before Google Play OAuth credentials exist.
 * Blocked unconditionally in production builds.
 */
export async function POST() {
  try {
    if (
      process.env.NODE_ENV === "production" ||
      process.env.ALLOW_LOCAL_DEV_LOGIN !== "true"
    ) {
      throw new ForbiddenError(
        "Local dev session login is disabled outside development",
        "DEV_LOGIN_DISABLED",
      );
    }

    const db = getDb();
    const now = new Date();
    const [user] = await db
      .insert(users)
      .values({
        googleSubject: "local-dev-android-tester",
        email: "tester@svaram.local",
        displayName: "Svaram USB Tester",
      })
      .onConflictDoUpdate({
        target: users.googleSubject,
        set: { updatedAt: now },
      })
      .returning();

    if (!user) {
      throw new Error("Failed to upsert local test user");
    }

    await db
      .insert(userPreferences)
      .values({
        userId: user.id,
        recognitionMode: "fixed",
        preferredLanguage: "en",
        preferredLanguageHints: ["en"],
        transcriptionLanguageMode: "specific",
        floatingEnabled: true,
        autoPunctuation: true,
        autoCapitalization: true,
      })
      .onConflictDoNothing({ target: userPreferences.userId });

    await getOrCreateCurrentUsagePeriod(db, user.id);

    const [preferences] = await db
      .select()
      .from(userPreferences)
      .where(eq(userPreferences.userId, user.id))
      .limit(1);

    const session = await issueSessionToken({
      userId: user.id,
      email: user.email,
    });

    return NextResponse.json({
      sessionToken: session.token,
      expiresAt: session.expiresAt,
      user: {
        id: user.id,
        email: user.email,
        displayName: user.displayName,
        avatarUrl: user.avatarUrl,
      },
      preferences: preferences
        ? {
            preferredLanguage: preferences.preferredLanguage,
            transcriptionLanguageMode: preferences.transcriptionLanguageMode,
            autoPunctuation: preferences.autoPunctuation,
            autoCapitalization: preferences.autoCapitalization,
          }
        : null,
    });
  } catch (error) {
    return handleApiError(error);
  }
}
