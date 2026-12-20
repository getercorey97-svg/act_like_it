-- =============================================================================
-- ACT LIKE IT™ — Phase 3 Additive Migration:
-- 1. public.daily_call_sheet_entries  (24H UTC Daily Call Sheet Leaderboard)
-- 2. public.actor_career_stats        (5-Pillar Skill Radar + Working Actor Streak)
-- 100% Idempotent · Safe RLS · Explicit GRANTs · $0 Extra Server Compute
-- =============================================================================

CREATE TABLE IF NOT EXISTS public.daily_call_sheet_entries (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  profile_id text NOT NULL,
  stage_handle text NOT NULL DEFAULT 'Studio Actor',
  avatar_id text NOT NULL DEFAULT 'method_marcus',
  date_key_utc text NOT NULL,
  scene_id text NOT NULL,
  scene_title text NOT NULL DEFAULT 'Daily Call Audition',
  best_score double precision NOT NULL DEFAULT 0.0
    CHECK (best_score >= 0.0 AND best_score <= 100.0),
  streak_count integer NOT NULL DEFAULT 1
    CHECK (streak_count >= 0),
  attempts_count integer NOT NULL DEFAULT 1
    CHECK (attempts_count >= 1),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT daily_call_sheet_entries_profile_date_uniq UNIQUE (profile_id, date_key_utc)
);

CREATE INDEX IF NOT EXISTS idx_daily_call_sheet_date_score
  ON public.daily_call_sheet_entries (date_key_utc, best_score DESC);

CREATE INDEX IF NOT EXISTS idx_daily_call_sheet_profile
  ON public.daily_call_sheet_entries (profile_id, updated_at DESC);

ALTER TABLE public.daily_call_sheet_entries ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS daily_call_sheet_select_all ON public.daily_call_sheet_entries;
CREATE POLICY daily_call_sheet_select_all
  ON public.daily_call_sheet_entries
  FOR SELECT
  TO authenticated, anon
  USING (true);

DROP POLICY IF EXISTS daily_call_sheet_insert_own ON public.daily_call_sheet_entries;
CREATE POLICY daily_call_sheet_insert_own
  ON public.daily_call_sheet_entries
  FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid()::text = profile_id);

DROP POLICY IF EXISTS daily_call_sheet_update_own ON public.daily_call_sheet_entries;
CREATE POLICY daily_call_sheet_update_own
  ON public.daily_call_sheet_entries
  FOR UPDATE
  TO authenticated
  USING (auth.uid()::text = profile_id)
  WITH CHECK (auth.uid()::text = profile_id);

CREATE TABLE IF NOT EXISTS public.actor_career_stats (
  profile_id text PRIMARY KEY,
  stage_handle text NOT NULL DEFAULT 'Studio Actor',
  avatar_id text NOT NULL DEFAULT 'method_marcus',
  total_takes integer NOT NULL DEFAULT 0
    CHECK (total_takes >= 0),
  drama_emotion_avg double precision NOT NULL DEFAULT 0.0
    CHECK (drama_emotion_avg >= 0.0 AND drama_emotion_avg <= 100.0),
  facial_micro_avg double precision NOT NULL DEFAULT 0.0
    CHECK (facial_micro_avg >= 0.0 AND facial_micro_avg <= 100.0),
  vocal_command_avg double precision NOT NULL DEFAULT 0.0
    CHECK (vocal_command_avg >= 0.0 AND vocal_command_avg <= 100.0),
  comedic_timing_avg double precision NOT NULL DEFAULT 0.0
    CHECK (comedic_timing_avg >= 0.0 AND comedic_timing_avg <= 100.0),
  improv_curveballs_avg double precision NOT NULL DEFAULT 0.0
    CHECK (improv_curveballs_avg >= 0.0 AND improv_curveballs_avg <= 100.0),
  career_rank_title text NOT NULL DEFAULT 'Extra',
  daily_streak_current integer NOT NULL DEFAULT 0
    CHECK (daily_streak_current >= 0),
  daily_streak_best integer NOT NULL DEFAULT 0
    CHECK (daily_streak_best >= 0),
  last_daily_call_utc text,
  unlocked_rewards jsonb NOT NULL DEFAULT '[]'::jsonb,
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_actor_career_stats_takes
  ON public.actor_career_stats (total_takes DESC, updated_at DESC);

ALTER TABLE public.actor_career_stats ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS actor_career_stats_select_authenticated ON public.actor_career_stats;
CREATE POLICY actor_career_stats_select_authenticated
  ON public.actor_career_stats
  FOR SELECT
  TO authenticated
  USING (true);

DROP POLICY IF EXISTS actor_career_stats_insert_own ON public.actor_career_stats;
CREATE POLICY actor_career_stats_insert_own
  ON public.actor_career_stats
  FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid()::text = profile_id);

DROP POLICY IF EXISTS actor_career_stats_update_own ON public.actor_career_stats;
CREATE POLICY actor_career_stats_update_own
  ON public.actor_career_stats
  FOR UPDATE
  TO authenticated
  USING (auth.uid()::text = profile_id)
  WITH CHECK (auth.uid()::text = profile_id);

GRANT SELECT ON public.daily_call_sheet_entries TO anon;
GRANT SELECT, INSERT, UPDATE ON public.daily_call_sheet_entries TO authenticated;
GRANT ALL ON public.daily_call_sheet_entries TO service_role;

GRANT SELECT, INSERT, UPDATE ON public.actor_career_stats TO authenticated;
GRANT ALL ON public.actor_career_stats TO service_role;
