import { eq } from "drizzle-orm";
import { NextResponse } from "next/server";
import { verifyGoogleCredentials } from "@/lib/auth/google";
import { issueSessionToken } from "@/lib/auth/session";
import { getDb } from "@/lib/database/client";
import { userPreferences, users } from "@/lib/database/schema";
import { handleApiError } from "@/lib/errors/api-error";
import { getOrCreateCurrentUsagePeriod } from "@/lib/services/usage.service";
import { enforceRateLimit } from "@/lib/utils/rate-limit";
import { googleAuthSchema } from "@/lib/validation/schemas";

export async function POST(request: Request) {
  try {
    const ip = request.headers.get("x-forwarded-for") ?? "unknown";
    enforceRateLimit(`auth:${ip}`, 20, 60_000);

    const body = await request.json();
    const { idToken, accessToken } = googleAuthSchema.parse(body);

    const identity = await verifyGoogleCredentials({ idToken, accessToken });
    const db = getDb();
    const now = new Date();

    const [user] = await db
      .insert(users)
      .values({
        googleSubject: identity.subject,
        email: identity.email,
        displayName: identity.displayName,
        avatarUrl: identity.avatarUrl,
      })
      .onConflictDoUpdate({
        target: users.googleSubject,
        set: {
          email: identity.email,
          displayName: identity.displayName,
          avatarUrl: identity.avatarUrl,
          updatedAt: now,
        },
      })
      .returning();

    if (!user) {
      throw new Error("Failed to upsert user");
    }

    await db
      .insert(userPreferences)
      .values({
        userId: user.id,
        preferredLanguage: "multi",
        transcriptionLanguageMode: "multilingual",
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
