-- Additive migration: Single-Player Story Mode ("Hollywood Rise — Season 1")
-- Stores per-profile 35-episode branching progression, unlocked endings, career stats,
-- daily free call sheet timestamp, and claimed Season 1 rewards in public.profiles.story_progress.

ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS story_progress JSONB DEFAULT NULL;

COMMENT ON COLUMN public.profiles.story_progress IS
  'Single-Player Story Mode Season 1 branching progress, discovered episodes (X/35), endings, and reward claims.';

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'profiles'
      AND policyname = 'Users can update their own story progress'
  ) THEN
    CREATE POLICY "Users can update their own story progress"
      ON public.profiles
      FOR UPDATE
      USING (auth.uid() = id)
      WITH CHECK (auth.uid() = id);
  END IF;
END $$;
