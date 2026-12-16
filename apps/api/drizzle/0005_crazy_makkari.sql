ALTER TABLE "user_preferences" ALTER COLUMN "floating_enabled" SET DEFAULT true;--> statement-breakpoint
UPDATE "user_preferences" SET "floating_enabled" = true WHERE "floating_enabled" = false;