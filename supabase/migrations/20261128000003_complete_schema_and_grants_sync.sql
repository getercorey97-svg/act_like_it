-- ============================================================================
-- ACT LIKE IT™ — Complete Schema, Storage Buckets, RLS, & Oct 30 2026 GRANT Sync
-- Migration: 20261128000003_complete_schema_and_grants_sync.sql
--
-- Non-destructive & 100% idempotent sync:
--   * Zero DROP TABLE / TRUNCATE / destructive DDL.
--   * Adds missing additive columns across profiles, lobbies, lobby_players,
--     and relaxes overly narrow qa_feedback bug_type check constraint.
--   * Ensures public.cutting_room_reels (plus cutting_room_takes,
--     cutting_room_ratings, ugc_moderation_reports) exist with RLS.
--   * Provisions `performance-clips` and `qa-screenshots` buckets + storage RLS.
--   * Applies explicit Oct 30, 2026 PostgreSQL Data API GRANT statements while
--     keeping `vip_tester_credentials` and `redeem_codes` strictly DENY-ALL.
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- ----------------------------------------------------------------------------
-- 1. ADDITIVE COLUMNS ON CORE TABLES (100% Idempotent)
-- ----------------------------------------------------------------------------
ALTER TABLE IF EXISTS public.profiles
  ADD COLUMN IF NOT EXISTS email text DEFAULT '',
  ADD COLUMN IF NOT EXISTS display_name text,
  ADD COLUMN IF NOT EXISTS avatar_archetype text DEFAULT 'the_method_actor',
  ADD COLUMN IF NOT EXISTS bio_tagline text DEFAULT '',
  ADD COLUMN IF NOT EXISTS xp_points integer DEFAULT 0,
  ADD COLUMN IF NOT EXISTS tokens_balance integer DEFAULT 50,
  ADD COLUMN IF NOT EXISTS ai_tokens integer DEFAULT 50,
  ADD COLUMN IF NOT EXISTS ai_token_balance integer DEFAULT 50,
  ADD COLUMN IF NOT EXISTS favorite_eras text[] DEFAULT ARRAY['1970–1999', '2000–2026']::text[],
  ADD COLUMN IF NOT EXISTS acting_strengths text[] DEFAULT ARRAY['Method Drama', 'Improv Comedy']::text[],
  ADD COLUMN IF NOT EXISTS unlocked_scene_packs text[] DEFAULT ARRAY[]::text[],
  ADD COLUMN IF NOT EXISTS onboarding_completed boolean DEFAULT false,
  ADD COLUMN IF NOT EXISTS casting_track text DEFAULT 'track_a_star',
  ADD COLUMN IF NOT EXISTS regional_dialect text DEFAULT 'Hollywood Standard',
  ADD COLUMN IF NOT EXISTS vocal_projection_db double precision DEFAULT -18.5,
  ADD COLUMN IF NOT EXISTS physical_style text DEFAULT 'High-Contrast Method',
  ADD COLUMN IF NOT EXISTS career_xp integer DEFAULT 1250,
  ADD COLUMN IF NOT EXISTS is_18_plus boolean DEFAULT false,
  ADD COLUMN IF NOT EXISTS telemetry_opt_in boolean DEFAULT true,
  ADD COLUMN IF NOT EXISTS is_tester boolean NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS is_admin boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS facial_baseline jsonb,
  ADD COLUMN IF NOT EXISTS story_progress jsonb DEFAULT NULL,
  ADD COLUMN IF NOT EXISTS character_upgrades jsonb NOT NULL DEFAULT '{}'::jsonb,
  ADD COLUMN IF NOT EXISTS vip_active boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS vip_plan_type text NOT NULL DEFAULT 'free',
  ADD COLUMN IF NOT EXISTS lifetime_pass boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS watermark_free boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS unlocked_packs text[] NOT NULL DEFAULT '{}'::text[],
  ADD COLUMN IF NOT EXISTS is_vip_tester boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS updated_at timestamptz NOT NULL DEFAULT now();

ALTER TABLE IF EXISTS public.lobbies
  ADD COLUMN IF NOT EXISTS selected_category text DEFAULT 'era_1970_1999',
  ADD COLUMN IF NOT EXISTS turn_selection_method text DEFAULT 'call_sheet_draw',
  ADD COLUMN IF NOT EXISTS current_player_index integer DEFAULT 0,
  ADD COLUMN IF NOT EXISTS used_scene_ids text[] DEFAULT ARRAY[]::text[],
  ADD COLUMN IF NOT EXISTS active_scene_payload jsonb,
  ADD COLUMN IF NOT EXISTS round_number integer DEFAULT 1,
  ADD COLUMN IF NOT EXISTS updated_at timestamptz NOT NULL DEFAULT now();

ALTER TABLE IF EXISTS public.lobby_players
  ADD COLUMN IF NOT EXISTS display_name text,
  ADD COLUMN IF NOT EXISTS avatar_archetype text DEFAULT 'the_method_actor',
  ADD COLUMN IF NOT EXISTS is_host boolean DEFAULT false,
  ADD COLUMN IF NOT EXISTS is_supporting_role boolean DEFAULT false,
  ADD COLUMN IF NOT EXISTS ai_telemetrics_score numeric(5,2) DEFAULT 0.00,
  ADD COLUMN IF NOT EXISTS peer_score numeric(5,2) DEFAULT 0.00,
  ADD COLUMN IF NOT EXISTS social_score numeric(5,2) DEFAULT 0.00,
  ADD COLUMN IF NOT EXISTS final_score numeric(5,2) DEFAULT 0.00;

-- Allow all telemetry & QA bug_type categories emitted by NDA/QA/Paywall clients
ALTER TABLE IF EXISTS public.qa_feedback
  DROP CONSTRAINT IF EXISTS qa_feedback_bug_type_check;

ALTER TABLE IF EXISTS public.qa_feedback
  ADD CONSTRAINT qa_feedback_bug_type_check
  CHECK (char_length(trim(coalesce(bug_type, ''))) > 0) NOT VALID;

-- ----------------------------------------------------------------------------
-- 2. SOCIAL TABLES: CUTTING ROOM REELS, TAKES, RATINGS & UGC MODERATION
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.cutting_room_reels (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  take_id text UNIQUE,
  player_id uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  actor_handle text NOT NULL,
  avatar_archetype_id text NOT NULL DEFAULT 'the_method_actor',
  scene_title text NOT NULL,
  film_or_series text NOT NULL DEFAULT 'ACT LIKE IT',
  release_year integer NOT NULL DEFAULT 2026,
  script_excerpt text NOT NULL DEFAULT '',
  director_comment_stamp text NOT NULL DEFAULT 'OFFICIAL STUDIO SCREEN TEST',
  ai_score numeric(5,2) NOT NULL DEFAULT 0.00,
  star_rating numeric(3,2) NOT NULL DEFAULT 5.00,
  ratings_count integer NOT NULL DEFAULT 1,
  share_count integer NOT NULL DEFAULT 0,
  video_url text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_cutting_room_reels_created_at
  ON public.cutting_room_reels (created_at DESC);
CREATE INDEX IF NOT EXISTS idx_cutting_room_reels_ai_score
  ON public.cutting_room_reels (ai_score DESC);

ALTER TABLE public.cutting_room_reels ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS cutting_room_reels_select_all ON public.cutting_room_reels;
CREATE POLICY cutting_room_reels_select_all
  ON public.cutting_room_reels
  FOR SELECT
  TO anon, authenticated
  USING (true);

DROP POLICY IF EXISTS cutting_room_reels_insert_all ON public.cutting_room_reels;
CREATE POLICY cutting_room_reels_insert_all
  ON public.cutting_room_reels
  FOR INSERT
  TO anon, authenticated
  WITH CHECK (char_length(trim(coalesce(actor_handle, ''))) > 0);

DROP POLICY IF EXISTS cutting_room_reels_update_all ON public.cutting_room_reels;
CREATE POLICY cutting_room_reels_update_all
  ON public.cutting_room_reels
  FOR UPDATE
  TO anon, authenticated
  USING (true)
  WITH CHECK (true);

CREATE TABLE IF NOT EXISTS public.cutting_room_takes (
  id text PRIMARY KEY,
  actor_handle text NOT NULL,
  avatar_archetype_id text NOT NULL DEFAULT 'the_method_actor',
  scene_title text NOT NULL,
  film_or_series text NOT NULL DEFAULT 'ACT LIKE IT',
  release_year integer NOT NULL DEFAULT 2026,
  script_excerpt text NOT NULL DEFAULT '',
  director_comment_stamp text NOT NULL DEFAULT 'OFFICIAL STUDIO SCREEN TEST',
  ai_telemetrics_score numeric(5,2) NOT NULL DEFAULT 0.00,
  video_url text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_cutting_room_takes_updated_at
  ON public.cutting_room_takes (updated_at DESC);

ALTER TABLE public.cutting_room_takes ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS cutting_room_takes_select_all ON public.cutting_room_takes;
CREATE POLICY cutting_room_takes_select_all
  ON public.cutting_room_takes
  FOR SELECT
  TO anon, authenticated
  USING (true);

DROP POLICY IF EXISTS cutting_room_takes_insert_all ON public.cutting_room_takes;
CREATE POLICY cutting_room_takes_insert_all
  ON public.cutting_room_takes
  FOR INSERT
  TO anon, authenticated
  WITH CHECK (char_length(trim(coalesce(id, ''))) > 0);

DROP POLICY IF EXISTS cutting_room_takes_update_all ON public.cutting_room_takes;
CREATE POLICY cutting_room_takes_update_all
  ON public.cutting_room_takes
  FOR UPDATE
  TO anon, authenticated
  USING (true)
  WITH CHECK (true);

CREATE TABLE IF NOT EXISTS public.cutting_room_ratings (
  take_id text NOT NULL,
  voter_id text NOT NULL,
  stars integer NOT NULL CHECK (stars >= 1 AND stars <= 5),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (take_id, voter_id)
);

ALTER TABLE public.cutting_room_ratings ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS cutting_room_ratings_select_all ON public.cutting_room_ratings;
CREATE POLICY cutting_room_ratings_select_all
  ON public.cutting_room_ratings
  FOR SELECT
  TO anon, authenticated
  USING (true);

DROP POLICY IF EXISTS cutting_room_ratings_insert_all ON public.cutting_room_ratings;
CREATE POLICY cutting_room_ratings_insert_all
  ON public.cutting_room_ratings
  FOR INSERT
  TO anon, authenticated
  WITH CHECK (stars >= 1 AND stars <= 5);

DROP POLICY IF EXISTS cutting_room_ratings_update_all ON public.cutting_room_ratings;
CREATE POLICY cutting_room_ratings_update_all
  ON public.cutting_room_ratings
  FOR UPDATE
  TO anon, authenticated
  USING (true)
  WITH CHECK (stars >= 1 AND stars <= 5);

CREATE TABLE IF NOT EXISTS public.ugc_moderation_reports (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  reported_handle text NOT NULL,
  take_id text NOT NULL DEFAULT 'lobby_report',
  reason text NOT NULL,
  reporter_id text NOT NULL DEFAULT 'local-actor',
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_ugc_moderation_reports_created_at
  ON public.ugc_moderation_reports (created_at DESC);

ALTER TABLE public.ugc_moderation_reports ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS ugc_moderation_reports_insert_all ON public.ugc_moderation_reports;
CREATE POLICY ugc_moderation_reports_insert_all
  ON public.ugc_moderation_reports
  FOR INSERT
  TO anon, authenticated
  WITH CHECK (char_length(trim(coalesce(reported_handle, ''))) > 0);

DROP POLICY IF EXISTS ugc_moderation_reports_select_auth ON public.ugc_moderation_reports;
CREATE POLICY ugc_moderation_reports_select_auth
  ON public.ugc_moderation_reports
  FOR SELECT
  TO authenticated
  USING (true);

-- ----------------------------------------------------------------------------
-- 3. STORAGE BUCKETS (`performance-clips`, `qa-screenshots`, `performance-loops`)
-- ----------------------------------------------------------------------------
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'performance-clips',
  'performance-clips',
  true,
  52428800,
  ARRAY['video/mp4', 'video/webm', 'audio/mp4', 'audio/mpeg', 'audio/webm']
)
ON CONFLICT (id) DO NOTHING;

DROP POLICY IF EXISTS "Public read performance-clips" ON storage.objects;
CREATE POLICY "Public read performance-clips"
  ON storage.objects
  FOR SELECT
  TO anon, authenticated
  USING (bucket_id = 'performance-clips');

DROP POLICY IF EXISTS "Players upload performance-clips" ON storage.objects;
CREATE POLICY "Players upload performance-clips"
  ON storage.objects
  FOR INSERT
  TO anon, authenticated
  WITH CHECK (bucket_id = 'performance-clips');

DROP POLICY IF EXISTS "Players overwrite performance-clips" ON storage.objects;
CREATE POLICY "Players overwrite performance-clips"
  ON storage.objects
  FOR UPDATE
  TO anon, authenticated
  USING (bucket_id = 'performance-clips')
  WITH CHECK (bucket_id = 'performance-clips');

INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'qa-screenshots',
  'qa-screenshots',
  true,
  10485760,
  ARRAY['image/png', 'image/jpeg', 'image/webp']
)
ON CONFLICT (id) DO NOTHING;

DROP POLICY IF EXISTS "qa_screenshots_select_public" ON storage.objects;
CREATE POLICY "qa_screenshots_select_public"
  ON storage.objects
  FOR SELECT
  TO anon, authenticated
  USING (bucket_id = 'qa-screenshots');

DROP POLICY IF EXISTS "qa_screenshots_insert_testers" ON storage.objects;
CREATE POLICY "qa_screenshots_insert_testers"
  ON storage.objects
  FOR INSERT
  TO anon, authenticated
  WITH CHECK (bucket_id = 'qa-screenshots');

DROP POLICY IF EXISTS "qa_screenshots_update_testers" ON storage.objects;
CREATE POLICY "qa_screenshots_update_testers"
  ON storage.objects
  FOR UPDATE
  TO anon, authenticated
  USING (bucket_id = 'qa-screenshots')
  WITH CHECK (bucket_id = 'qa-screenshots');

-- ----------------------------------------------------------------------------
-- 4. SECURITY RE-ASSERTION ON PRIVATE TABLES (DENY-ALL RLS + REVOKE ALL)
-- ----------------------------------------------------------------------------
DO $$
BEGIN
  IF to_regclass('public.vip_tester_credentials') IS NOT NULL THEN
    ALTER TABLE public.vip_tester_credentials ENABLE ROW LEVEL SECURITY;
    REVOKE ALL ON TABLE public.vip_tester_credentials FROM PUBLIC, anon, authenticated;
    DROP POLICY IF EXISTS vip_tester_credentials_deny_all ON public.vip_tester_credentials;
    CREATE POLICY vip_tester_credentials_deny_all
      ON public.vip_tester_credentials
      FOR ALL
      TO anon, authenticated
      USING (false)
      WITH CHECK (false);
  END IF;

  IF to_regclass('public.redeem_codes') IS NOT NULL THEN
    ALTER TABLE public.redeem_codes ENABLE ROW LEVEL SECURITY;
    REVOKE ALL ON TABLE public.redeem_codes FROM PUBLIC, anon, authenticated;
    DROP POLICY IF EXISTS redeem_codes_deny_all ON public.redeem_codes;
    CREATE POLICY redeem_codes_deny_all
      ON public.redeem_codes
      FOR ALL
      TO anon, authenticated
      USING (false)
      WITH CHECK (false);
  END IF;
END $$;

-- ----------------------------------------------------------------------------
-- 5. EXPLICIT OCT 30, 2026 DATA API GRANTS (SCHEMA + TABLES + RPC FUNCTIONS)
-- ----------------------------------------------------------------------------
GRANT USAGE ON SCHEMA public TO anon, authenticated;

GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.profiles TO anon, authenticated;
GRANT SELECT ON TABLE public.scenes TO anon, authenticated;
GRANT SELECT ON TABLE public.scenes_late_night_after_hours TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.lobbies TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.lobby_players TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.match_history TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.qa_feedback TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.nda_tester_approvals TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.cutting_room_reels TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.cutting_room_takes TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.cutting_room_ratings TO anon, authenticated;
GRANT INSERT ON TABLE public.ugc_moderation_reports TO anon, authenticated;
GRANT SELECT ON TABLE public.ugc_moderation_reports TO authenticated;
GRANT INSERT ON TABLE public.paywall_intent_logs TO anon, authenticated;
GRANT SELECT ON TABLE public.paywall_intent_logs TO authenticated;

-- Explicitly grant execute permissions on all 9 SECURITY DEFINER RPCs
GRANT EXECUTE ON FUNCTION public.verify_hardware_bound_passcode(text, text) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.check_tester_nda_status(text, text) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.verify_vip_tester_login(text, text) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.check_vip_tester_slot_status(integer, text) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.founder_list_vip_tester_slots() TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.founder_upsert_vip_tester_slot(integer, text, text, text, boolean) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.redeem_supporter_code(text, text) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.founder_generate_promo_codes(text, integer) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.founder_list_paywall_intent_logs(integer) TO anon, authenticated;

-- ----------------------------------------------------------------------------
-- 6. REALTIME PUBLICATION SYNC (IDEMPOTENT)
-- ----------------------------------------------------------------------------
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    IF NOT EXISTS (
      SELECT 1 FROM pg_publication_tables
      WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'cutting_room_reels'
    ) THEN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.cutting_room_reels;
    END IF;

    IF NOT EXISTS (
      SELECT 1 FROM pg_publication_tables
      WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'cutting_room_takes'
    ) THEN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.cutting_room_takes;
    END IF;

    IF NOT EXISTS (
      SELECT 1 FROM pg_publication_tables
      WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'match_history'
    ) THEN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.match_history;
    END IF;
  END IF;
EXCEPTION
  WHEN OTHERS THEN NULL;
END $$;
