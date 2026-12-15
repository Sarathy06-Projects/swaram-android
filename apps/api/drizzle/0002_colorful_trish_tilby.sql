ALTER TABLE "user_preferences" ADD COLUMN "recognition_mode" text DEFAULT 'auto' NOT NULL;--> statement-breakpoint
ALTER TABLE "user_preferences" ADD COLUMN "writing_style" text DEFAULT 'native' NOT NULL;--> statement-breakpoint
ALTER TABLE "user_preferences" ADD COLUMN "per_language_writing_preferences" jsonb DEFAULT '{"ta":"native","te":"native","kn":"native","ml":"native","hi":"native"}'::jsonb NOT NULL;--> statement-breakpoint
ALTER TABLE "user_preferences" ADD COLUMN "preferred_language_hints" jsonb DEFAULT '[]'::jsonb NOT NULL;--> statement-breakpoint
ALTER TABLE "user_preferences" ADD COLUMN "settings_updated_at" timestamp with time zone DEFAULT now() NOT NULL;