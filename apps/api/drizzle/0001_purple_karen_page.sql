ALTER TABLE "user_preferences" ADD COLUMN "history_enabled" boolean DEFAULT true NOT NULL;--> statement-breakpoint
ALTER TABLE "user_preferences" ADD COLUMN "haptic_feedback" boolean DEFAULT true NOT NULL;--> statement-breakpoint
ALTER TABLE "user_preferences" ADD COLUMN "floating_enabled" boolean DEFAULT false NOT NULL;