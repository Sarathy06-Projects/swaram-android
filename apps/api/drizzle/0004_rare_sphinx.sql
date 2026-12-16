ALTER TABLE "user_preferences" ALTER COLUMN "recognition_mode" SET DEFAULT 'fixed';--> statement-breakpoint
ALTER TABLE "user_preferences" ALTER COLUMN "preferred_language" SET DEFAULT 'en';--> statement-breakpoint
ALTER TABLE "user_preferences" ALTER COLUMN "preferred_language_hints" SET DEFAULT '["en"]'::jsonb;--> statement-breakpoint
ALTER TABLE "user_preferences" ALTER COLUMN "transcription_language_mode" SET DEFAULT 'specific';