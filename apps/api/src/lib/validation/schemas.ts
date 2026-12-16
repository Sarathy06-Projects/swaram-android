import { z } from "zod";

const writingStyleSchema = z.enum(["native", "romanized"]);
const languageCodeSchema = z
  .string()
  .min(2)
  .max(20)
  .regex(/^[a-zA-Z0-9-]+$/, "Invalid language code");

export const googleAuthSchema = z
  .object({
    idToken: z.string().min(20, "Invalid Google ID token").max(4096).optional(),
    accessToken: z.string().min(20, "Invalid Google access token").max(4096).optional(),
  })
  .refine((val) => Boolean(val.idToken || val.accessToken), {
    message: "Either idToken or accessToken is required",
  });

export const updatePreferencesSchema = z.object({
  recognitionMode: z.enum(["auto", "fixed"]).optional(),
  preferredLanguage: z.union([languageCodeSchema, z.null()]).optional(),
  writingStyle: writingStyleSchema.optional(),
  perLanguageWritingPreferences: z.record(z.string(), writingStyleSchema).optional(),
  preferredLanguageHints: z.array(languageCodeSchema).max(105).optional(),
  settingsUpdatedAt: z.string().datetime().optional(),
  transcriptionLanguageMode: z.enum(["multilingual", "specific"]).optional(),
  autoPunctuation: z.boolean().optional(),
  autoCapitalization: z.boolean().optional(),
  historyEnabled: z.boolean().optional(),
  hapticFeedback: z.boolean().optional(),
  floatingEnabled: z.boolean().optional(),
});

export const updateTranscriptSchema = z.object({
  transcriptText: z.string().trim().min(1, "Transcript text cannot be empty").max(100_000),
});

export const authorizeTranscriptionSchema = z.object({
  recognitionMode: z.enum(["auto", "fixed"]).optional(),
  language: z.union([languageCodeSchema, z.null()]).optional(),
  preferredLanguage: z.union([languageCodeSchema, z.null()]).optional(),
  preferredLanguageHints: z.array(languageCodeSchema).max(105).optional(),
  writingStyle: writingStyleSchema.optional(),
  codeSwitchEnglish: z.boolean().optional(),
  indianEnglishAccent: z.boolean().optional(),
  customKeyterms: z.array(z.string().trim().min(1).max(64)).max(50).optional(),
  autoPunctuation: z.boolean().optional(),
  estimatedDurationSeconds: z.number().int().min(1).max(10800).optional(),
});

export const completeTranscriptionSchema = z.object({
  jobId: z.string().uuid("Invalid jobId"),
  status: z.enum(["completed", "failed"]),
  transcriptText: z.string().max(100_000).optional(),
  detectedLanguage: z.string().max(20).optional(),
  confidence: z.number().min(0).max(1).optional(),
  audioDurationSeconds: z.number().min(0).max(10801).optional(),
  deepgramRequestId: z.string().min(1).max(128).optional(),
  errorCode: z.string().max(64).optional(),
});

export const historyQuerySchema = z.object({
  page: z.coerce.number().int().min(1).default(1),
  limit: z.coerce.number().int().min(1).max(50).default(20),
});

export const verifySubscriptionSchema = z.object({
  productId: z.string().min(1).max(128),
  purchaseToken: z.string().min(10).max(2048),
  orderId: z.string().max(128).optional(),
});

export const updateNotificationsSchema = z.object({
  notificationId: z.string().uuid().optional(),
  markAllRead: z.boolean().optional(),
  dismissRead: z.boolean().optional(),
});
