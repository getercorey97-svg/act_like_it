-- Additive migration: Add per-actor 5-second Neutral Face Baseline JSONB storage
-- to public.profiles for delta-normalized on-device ML Kit facial cue telemetry.
-- Strictly non-destructive (IF NOT EXISTS) and preserves all existing columns & policies.

ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS facial_baseline JSONB;

COMMENT ON COLUMN public.profiles.facial_baseline IS
  'Per-actor 5-second Dressing Room neutral face baseline (resting smile, eye openness, brow gap, mouth aperture, head pose, face width ratio, calibrated timestamp).';

-- Ensure authenticated users can read and update their own facial_baseline safely
DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public' AND c.relname = 'profiles'
  ) THEN
    IF NOT EXISTS (
      SELECT 1 FROM pg_policies
      WHERE schemaname = 'public'
        AND tablename = 'profiles'
        AND policyname = 'profiles_owner_update_facial_baseline'
    ) THEN
      CREATE POLICY profiles_owner_update_facial_baseline
        ON public.profiles
        FOR UPDATE
        TO authenticated
        USING (auth.uid()::text = id::text)
        WITH CHECK (auth.uid()::text = id::text);
    END IF;
  END IF;
END $$;
