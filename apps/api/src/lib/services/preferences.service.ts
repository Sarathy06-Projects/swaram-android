import { eq } from "drizzle-orm";
import type { DatabaseClient } from "@/lib/database/client";
import { userPreferences, type UserPreference } from "@/lib/database/schema";
import { NotFoundError } from "@/lib/errors/api-error";
import {
  DEFAULT_LANGUAGE_HINTS,
  DEFAULT_PER_LANGUAGE_WRITING_PREFS,
  getLanguageCapability,
  resolveFixedLanguageOrThrow,
  sanitizeSelectedLanguages,
  type RecognitionMode,
  type WritingStyle,
} from "@/lib/language/capabilities";

export interface SerializedPreferences {
  recognitionMode: RecognitionMode;
  preferredLanguage: string | null;
  writingStyle: WritingStyle;
  perLanguageWritingPreferences: Record<string, WritingStyle>;
  preferredLanguageHints: string[];
  settingsUpdatedAt: string;
  transcriptionLanguageMode: "multilingual" | "specific";
  autoPunctuation: boolean;
  autoCapitalization: boolean;
  historyEnabled: boolean;
  hapticFeedback: boolean;
  floatingEnabled: boolean;
}

export function serializePreferences(row: UserPreference): SerializedPreferences {
  const mode: RecognitionMode =
    row.recognitionMode === "auto" ? "auto" : "fixed";
  const preferredLanguage =
    mode === "auto"
      ? null
      : (row.preferredLanguage === "multi" || !row.preferredLanguage
          ? "en"
          : row.preferredLanguage);
  const writingStyle: WritingStyle =
    row.writingStyle === "romanized" ? "romanized" : "native";

  return {
    recognitionMode: mode,
    preferredLanguage,
    writingStyle,
    perLanguageWritingPreferences: {
      ...DEFAULT_PER_LANGUAGE_WRITING_PREFS,
      ...(row.perLanguageWritingPreferences ?? {}),
    },
    preferredLanguageHints: row.preferredLanguageHints ?? [...DEFAULT_LANGUAGE_HINTS],
    settingsUpdatedAt: (row.settingsUpdatedAt ?? row.updatedAt).toISOString(),
    transcriptionLanguageMode: mode === "auto" ? "multilingual" : "specific",
    autoPunctuation: row.autoPunctuation,
    autoCapitalization: row.autoCapitalization,
    historyEnabled: row.historyEnabled,
    hapticFeedback: row.hapticFeedback,
    floatingEnabled: row.floatingEnabled,
  };
}

export interface UpdatePreferencesInput {
  recognitionMode?: "auto" | "fixed";
  preferredLanguage?: string | null;
  writingStyle?: WritingStyle;
  perLanguageWritingPreferences?: Record<string, WritingStyle>;
  preferredLanguageHints?: string[];
  settingsUpdatedAt?: string;
  transcriptionLanguageMode?: "multilingual" | "specific";
  autoPunctuation?: boolean;
  autoCapitalization?: boolean;
  historyEnabled?: boolean;
  hapticFeedback?: boolean;
  floatingEnabled?: boolean;
}

export async function updateUserSpeechPreferences(
  db: DatabaseClient,
  userId: string,
  input: UpdatePreferencesInput,
): Promise<SerializedPreferences> {
  const [existing] = await db
    .select()
    .from(userPreferences)
    .where(eq(userPreferences.userId, userId))
    .limit(1);

  if (!existing) {
    throw new NotFoundError("User preferences not found", "PREFERENCES_NOT_FOUND");
  }

  // Respect client timestamp ordering when supplied so offline retries don't overwrite newer edits.
  if (input.settingsUpdatedAt) {
    const incomingMs = Date.parse(input.settingsUpdatedAt);
    const existingMs = (existing.settingsUpdatedAt ?? existing.updatedAt).getTime();
    if (Number.isFinite(incomingMs) && incomingMs < existingMs - 1000) {
      return serializePreferences(existing);
    }
  }

  const nextMode: RecognitionMode =
    input.recognitionMode ??
    (input.transcriptionLanguageMode === "specific"
      ? "fixed"
      : input.transcriptionLanguageMode === "multilingual"
        ? "auto"
        : input.preferredLanguage && input.preferredLanguage !== "multi"
          ? "fixed"
          : existing.recognitionMode === "fixed"
            ? "fixed"
            : "auto");

  let nextDbLang = existing.preferredLanguage;
  if (nextMode === "auto") {
    nextDbLang = "multi";
  } else {
    const candidate =
      input.preferredLanguage !== undefined
        ? input.preferredLanguage
        : existing.preferredLanguage;
    if (candidate && candidate !== "multi") {
      const capability = resolveFixedLanguageOrThrow(candidate);
      nextDbLang = capability.code;
    } else if (nextMode === "fixed") {
      resolveFixedLanguageOrThrow(candidate);
    }
  }

  const mergedPerLang: Record<string, WritingStyle> = {
    ...DEFAULT_PER_LANGUAGE_WRITING_PREFS,
    ...(existing.perLanguageWritingPreferences ?? {}),
    ...(input.perLanguageWritingPreferences ?? {}),
  };

  let nextWritingStyle: WritingStyle =
    input.writingStyle ??
    (existing.writingStyle === "romanized" ? "romanized" : "native");

  if (nextMode === "fixed" && nextDbLang !== "multi") {
    const supportsRomanized =
      getLanguageCapability(nextDbLang)?.supportsRomanized ?? false;
    if (input.writingStyle !== undefined) {
      if (supportsRomanized) {
        mergedPerLang[nextDbLang] = input.writingStyle;
      }
      nextWritingStyle = supportsRomanized ? input.writingStyle : "native";
    } else if (!supportsRomanized) {
      nextWritingStyle = "native";
    } else {
      nextWritingStyle = mergedPerLang[nextDbLang] ?? "native";
    }
  }

  let nextHints = existing.preferredLanguageHints ?? [...DEFAULT_LANGUAGE_HINTS];
  if (input.preferredLanguageHints !== undefined) {
    nextHints = sanitizeSelectedLanguages(input.preferredLanguageHints);
  }

  const now = new Date();
  const [updated] = await db
    .update(userPreferences)
    .set({
      recognitionMode: nextMode,
      preferredLanguage: nextDbLang,
      writingStyle: nextWritingStyle,
      perLanguageWritingPreferences: mergedPerLang,
      preferredLanguageHints: nextHints,
      settingsUpdatedAt: now,
      transcriptionLanguageMode: nextMode === "auto" ? "multilingual" : "specific",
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
    .where(eq(userPreferences.userId, userId))
    .returning();

  if (!updated) {
    throw new NotFoundError("User preferences not found", "PREFERENCES_NOT_FOUND");
  }

  return serializePreferences(updated);
}
