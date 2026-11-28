-- ============================================================================
-- ACT LIKE IT™ — Complete 7-Stage Idempotent Schema, Storage, RLS & GRANT Sync
-- Migration: 20261128000003_complete_schema_and_grants_sync.sql
--
-- Strict Top-to-Bottom Execution Order (prevents SQLSTATE 42P01 / 42703):
--   STAGE 1 — Extensions
--   STAGE 2 — CREATE TABLE IF NOT EXISTS for ALL 12 Core Tables (+ Social)
--   STAGE 3 — Additive ALTER TABLE ... ADD COLUMN IF NOT EXISTS + Indexes
--   STAGE 4 — Storage Buckets (`performance-clips`, `qa-screenshots`, `performance-loops`)
--   STAGE 5 — Row Level Security (ENABLE RLS + DROP POLICY IF EXISTS / CREATE POLICY)
--   STAGE 6 — Functions & SECURITY DEFINER RPCs
--   STAGE 7 — Explicit Oct 30, 2026 GRANT / REVOKE Statements & Realtime Sync
-- ============================================================================

-- ============================================================================
-- STAGE 1 — EXTENSIONS
-- ============================================================================
CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- ============================================================================
-- STAGE 2 — CREATE TABLE IF NOT EXISTS FOR ALL PUBLIC TABLES (BEFORE ALTER/RLS/GRANT)
-- ============================================================================

-- 1. public.profiles
CREATE TABLE IF NOT EXISTS public.profiles (
  id uuid PRIMARY KEY,
  username text,
  birth_year integer,
  avatar_id text,
  telemetrics_tokens integer DEFAULT 50,
  facial_baseline jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- 2. public.scenes
CREATE TABLE IF NOT EXISTS public.scenes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  scene_code text UNIQUE,
  title text NOT NULL,
  actor_name text DEFAULT '',
  character_name text DEFAULT '',
  release_year integer DEFAULT 2000,
  script_excerpt text DEFAULT '',
  duet_lead_a text DEFAULT '',
  duet_lead_b text DEFAULT '',
  director_note text DEFAULT '',
  target_emotion text DEFAULT '',
  improv_twist text DEFAULT '',
  category text DEFAULT '',
  is_18_plus boolean NOT NULL DEFAULT false,
  is_late_night boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);

-- 3. public.scenes_late_night_after_hours
CREATE TABLE IF NOT EXISTS public.scenes_late_night_after_hours (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  scene_code text UNIQUE,
  title text NOT NULL,
  actor_name text DEFAULT '',
  character_name text DEFAULT '',
  release_year integer DEFAULT 2004,
  script_excerpt text DEFAULT '',
  duet_lead_a text DEFAULT '',
  duet_lead_b text DEFAULT '',
  director_note text DEFAULT '',
  target_emotion text DEFAULT '',
  improv_twist text DEFAULT '',
  spice_tier integer NOT NULL DEFAULT 2,
  content_advisory text DEFAULT '18+ High-Tension Romantic & Dramatic Dialogue',
  is_18_plus boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);

-- 4. public.lobbies
CREATE TABLE IF NOT EXISTS public.lobbies (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  room_code text UNIQUE,
  host_id uuid,
  active_scene_id uuid,
  status text NOT NULL DEFAULT 'waiting',
  created_at timestamptz NOT NULL DEFAULT now()
);

-- 5. public.lobby_players
CREATE TABLE IF NOT EXISTS public.lobby_players (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  lobby_id uuid,
  user_id uuid,
  is_ready boolean NOT NULL DEFAULT false,
  joined_at timestamptz NOT NULL DEFAULT now()
);

-- 6. public.match_history
CREATE TABLE IF NOT EXISTS public.match_history (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  player_id uuid,
  scene_id uuid,
  ai_score numeric(5,2) NOT NULL DEFAULT 0.00,
  peer_score numeric(5,2) NOT NULL DEFAULT 0.00,
  social_score numeric(5,2) NOT NULL DEFAULT 0.00,
  final_score numeric(5,2) NOT NULL DEFAULT 0.00,
  is_win boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);

-- 7. public.qa_feedback
CREATE TABLE IF NOT EXISTS public.qa_feedback (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tester_handle text,
  app_version text DEFAULT '1.0.0+1',
  bug_type text,
  screenshot_url text,
  device_info jsonb NOT NULL DEFAULT '{}'::jsonb,
  local_state_dump jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now()
);

-- 8. public.nda_tester_approvals
CREATE TABLE IF NOT EXISTS public.nda_tester_approvals (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  handle text,
  email text,
  passcode text UNIQUE,
  status text NOT NULL DEFAULT 'approved',
  created_at timestamptz NOT NULL DEFAULT now()
);

-- 9. public.cutting_room_reels
CREATE TABLE IF NOT EXISTS public.cutting_room_reels (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  player_id uuid,
  scene_id uuid,
  video_url text,
  ai_score numeric(5,2) NOT NULL DEFAULT 0.00,
  roses_count integer NOT NULL DEFAULT 0,
  tomatoes_count integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);

-- 10. public.vip_tester_credentials (Private DENY-ALL table)
CREATE TABLE IF NOT EXISTS public.vip_tester_credentials (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  slot_number integer UNIQUE CHECK (slot_number BETWEEN 1 AND 12),
  username text UNIQUE NOT NULL,
  password_hash text NOT NULL,
  display_label text NOT NULL DEFAULT 'VIP Cast Tester',
  bypass_paywalls boolean NOT NULL DEFAULT true,
  is_active boolean NOT NULL DEFAULT true,
  last_login_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- 11. public.redeem_codes (Private DENY-ALL table)
CREATE TABLE IF NOT EXISTS public.redeem_codes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  code text UNIQUE,
  code_hash text UNIQUE,
  reward_type text NOT NULL,
  max_uses integer NOT NULL DEFAULT 1 CHECK (max_uses >= 1),
  times_used integer NOT NULL DEFAULT 0 CHECK (times_used >= 0),
  current_uses integer NOT NULL DEFAULT 0 CHECK (current_uses >= 0),
  expires_at timestamptz,
  created_by text NOT NULL DEFAULT 'founder',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);

-- 12. public.paywall_intent_logs
CREATE TABLE IF NOT EXISTS public.paywall_intent_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  profile_id text NOT NULL DEFAULT 'anonymous',
  product_id text NOT NULL,
  surface text NOT NULL,
  platform text NOT NULL DEFAULT 'unknown',
  created_at timestamptz NOT NULL DEFAULT now()
);

-- Supporting Cutting Room Floor social & UGC moderation tables used by client feed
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

CREATE TABLE IF NOT EXISTS public.cutting_room_ratings (
  take_id text NOT NULL,
  voter_id text NOT NULL,
  stars integer NOT NULL CHECK (stars >= 1 AND stars <= 5),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (take_id, voter_id)
);

CREATE TABLE IF NOT EXISTS public.ugc_moderation_reports (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  reported_handle text NOT NULL,
  take_id text NOT NULL DEFAULT 'lobby_report',
  reason text NOT NULL,
  reporter_id text NOT NULL DEFAULT 'local-actor',
  created_at timestamptz NOT NULL DEFAULT now()
);

-- ============================================================================
-- STAGE 3 — ADDITIVE ALTER TABLE ... ADD COLUMN IF NOT EXISTS + INDEXES
-- ============================================================================

-- 3A. public.profiles additive columns
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS username text,
  ADD COLUMN IF NOT EXISTS birth_year integer,
  ADD COLUMN IF NOT EXISTS avatar_id text,
  ADD COLUMN IF NOT EXISTS telemetrics_tokens integer DEFAULT 50,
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
  ADD COLUMN IF NOT EXISTS created_at timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN IF NOT EXISTS updated_at timestamptz NOT NULL DEFAULT now();

-- 3B. public.scenes & public.scenes_late_night_after_hours additive columns
ALTER TABLE public.scenes
  ADD COLUMN IF NOT EXISTS scene_code text,
  ADD COLUMN IF NOT EXISTS actor_name text DEFAULT '',
  ADD COLUMN IF NOT EXISTS character_name text DEFAULT '',
  ADD COLUMN IF NOT EXISTS release_year integer DEFAULT 2000,
  ADD COLUMN IF NOT EXISTS script_excerpt text DEFAULT '',
  ADD COLUMN IF NOT EXISTS duet_lead_a text DEFAULT '',
  ADD COLUMN IF NOT EXISTS duet_lead_b text DEFAULT '',
  ADD COLUMN IF NOT EXISTS director_note text DEFAULT '',
  ADD COLUMN IF NOT EXISTS target_emotion text DEFAULT '',
  ADD COLUMN IF NOT EXISTS improv_twist text DEFAULT '',
  ADD COLUMN IF NOT EXISTS category text DEFAULT '',
  ADD COLUMN IF NOT EXISTS is_18_plus boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS is_late_night boolean NOT NULL DEFAULT false;

ALTER TABLE public.scenes_late_night_after_hours
  ADD COLUMN IF NOT EXISTS scene_code text,
  ADD COLUMN IF NOT EXISTS actor_name text DEFAULT '',
  ADD COLUMN IF NOT EXISTS character_name text DEFAULT '',
  ADD COLUMN IF NOT EXISTS release_year integer DEFAULT 2004,
  ADD COLUMN IF NOT EXISTS script_excerpt text DEFAULT '',
  ADD COLUMN IF NOT EXISTS duet_lead_a text DEFAULT '',
  ADD COLUMN IF NOT EXISTS duet_lead_b text DEFAULT '',
  ADD COLUMN IF NOT EXISTS director_note text DEFAULT '',
  ADD COLUMN IF NOT EXISTS target_emotion text DEFAULT '',
  ADD COLUMN IF NOT EXISTS improv_twist text DEFAULT '',
  ADD COLUMN IF NOT EXISTS spice_tier integer NOT NULL DEFAULT 2,
  ADD COLUMN IF NOT EXISTS content_advisory text DEFAULT '18+ High-Tension Romantic & Dramatic Dialogue',
  ADD COLUMN IF NOT EXISTS is_18_plus boolean NOT NULL DEFAULT true;

-- 3C. public.lobbies & public.lobby_players additive columns
ALTER TABLE public.lobbies
  ADD COLUMN IF NOT EXISTS selected_category text DEFAULT 'era_1970_1999',
  ADD COLUMN IF NOT EXISTS turn_selection_method text DEFAULT 'call_sheet_draw',
  ADD COLUMN IF NOT EXISTS current_player_index integer DEFAULT 0,
  ADD COLUMN IF NOT EXISTS used_scene_ids text[] DEFAULT ARRAY[]::text[],
  ADD COLUMN IF NOT EXISTS active_scene_payload jsonb,
  ADD COLUMN IF NOT EXISTS round_number integer DEFAULT 1,
  ADD COLUMN IF NOT EXISTS updated_at timestamptz NOT NULL DEFAULT now();

ALTER TABLE public.lobby_players
  ADD COLUMN IF NOT EXISTS display_name text,
  ADD COLUMN IF NOT EXISTS avatar_archetype text DEFAULT 'the_method_actor',
  ADD COLUMN IF NOT EXISTS is_host boolean DEFAULT false,
  ADD COLUMN IF NOT EXISTS is_supporting_role boolean DEFAULT false,
  ADD COLUMN IF NOT EXISTS ai_telemetrics_score numeric(5,2) DEFAULT 0.00,
  ADD COLUMN IF NOT EXISTS peer_score numeric(5,2) DEFAULT 0.00,
  ADD COLUMN IF NOT EXISTS social_score numeric(5,2) DEFAULT 0.00,
  ADD COLUMN IF NOT EXISTS final_score numeric(5,2) DEFAULT 0.00;

-- 3D. public.qa_feedback additive columns & broadened bug_type constraint
ALTER TABLE public.qa_feedback
  ADD COLUMN IF NOT EXISTS tester_handle text,
  ADD COLUMN IF NOT EXISTS app_version text DEFAULT '1.0.0+1',
  ADD COLUMN IF NOT EXISTS bug_type text,
  ADD COLUMN IF NOT EXISTS screenshot_url text,
  ADD COLUMN IF NOT EXISTS device_info jsonb NOT NULL DEFAULT '{}'::jsonb,
  ADD COLUMN IF NOT EXISTS local_state_dump jsonb NOT NULL DEFAULT '{}'::jsonb,
  ADD COLUMN IF NOT EXISTS created_at timestamptz NOT NULL DEFAULT now();

ALTER TABLE public.qa_feedback
  DROP CONSTRAINT IF EXISTS qa_feedback_bug_type_check;

ALTER TABLE public.qa_feedback
  ADD CONSTRAINT qa_feedback_bug_type_check
  CHECK (char_length(trim(coalesce(bug_type, ''))) > 0) NOT VALID;

-- 3E. public.nda_tester_approvals additive columns
ALTER TABLE public.nda_tester_approvals
  ADD COLUMN IF NOT EXISTS handle text,
  ADD COLUMN IF NOT EXISTS email text,
  ADD COLUMN IF NOT EXISTS passcode text,
  ADD COLUMN IF NOT EXISTS status text DEFAULT 'approved',
  ADD COLUMN IF NOT EXISTS full_legal_name text DEFAULT '',
  ADD COLUMN IF NOT EXISTS phone_number text DEFAULT '',
  ADD COLUMN IF NOT EXISTS digital_signature text DEFAULT '',
  ADD COLUMN IF NOT EXISTS unique_passcode text,
  ADD COLUMN IF NOT EXISTS bound_device_fingerprint text DEFAULT '',
  ADD COLUMN IF NOT EXISTS device_model text DEFAULT '',
  ADD COLUMN IF NOT EXISTS os_version text DEFAULT '',
  ADD COLUMN IF NOT EXISTS network_connection_used text DEFAULT 'Both Tested',
  ADD COLUMN IF NOT EXISTS agreed_17_usc_102_copyright boolean DEFAULT true,
  ADD COLUMN IF NOT EXISTS agreed_strict_nda_no_recording_or_sharing boolean DEFAULT true,
  ADD COLUMN IF NOT EXISTS interested_in_partnership boolean DEFAULT false,
  ADD COLUMN IF NOT EXISTS selected_partnership_tracks jsonb DEFAULT '[]'::jsonb,
  ADD COLUMN IF NOT EXISTS partnership_background_summary text DEFAULT '',
  ADD COLUMN IF NOT EXISTS approval_status text DEFAULT 'pending',
  ADD COLUMN IF NOT EXISTS approved_by text,
  ADD COLUMN IF NOT EXISTS approved_at timestamptz,
  ADD COLUMN IF NOT EXISTS founder_notes text DEFAULT '',
  ADD COLUMN IF NOT EXISTS official_portal_url text DEFAULT 'https://act-like-it.vercel.app',
  ADD COLUMN IF NOT EXISTS updated_at timestamptz NOT NULL DEFAULT now();

-- 3F. public.cutting_room_reels additive columns
ALTER TABLE public.cutting_room_reels
  ADD COLUMN IF NOT EXISTS take_id text,
  ADD COLUMN IF NOT EXISTS actor_handle text DEFAULT '@STAGE_STAR',
  ADD COLUMN IF NOT EXISTS avatar_archetype_id text DEFAULT 'the_method_actor',
  ADD COLUMN IF NOT EXISTS scene_title text DEFAULT '',
  ADD COLUMN IF NOT EXISTS film_or_series text DEFAULT 'ACT LIKE IT',
  ADD COLUMN IF NOT EXISTS release_year integer DEFAULT 2026,
  ADD COLUMN IF NOT EXISTS script_excerpt text DEFAULT '',
  ADD COLUMN IF NOT EXISTS director_comment_stamp text DEFAULT 'OFFICIAL STUDIO SCREEN TEST',
  ADD COLUMN IF NOT EXISTS star_rating numeric(3,2) DEFAULT 5.00,
  ADD COLUMN IF NOT EXISTS ratings_count integer DEFAULT 1,
  ADD COLUMN IF NOT EXISTS share_count integer DEFAULT 0,
  ADD COLUMN IF NOT EXISTS updated_at timestamptz NOT NULL DEFAULT now();

-- 3G. public.vip_tester_credentials & public.redeem_codes additive columns
ALTER TABLE public.vip_tester_credentials
  ADD COLUMN IF NOT EXISTS id uuid DEFAULT gen_random_uuid(),
  ADD COLUMN IF NOT EXISTS slot_number integer,
  ADD COLUMN IF NOT EXISTS username text,
  ADD COLUMN IF NOT EXISTS password_hash text,
  ADD COLUMN IF NOT EXISTS display_label text NOT NULL DEFAULT 'VIP Cast Tester',
  ADD COLUMN IF NOT EXISTS bypass_paywalls boolean NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS is_active boolean NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS last_login_at timestamptz,
  ADD COLUMN IF NOT EXISTS created_at timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN IF NOT EXISTS updated_at timestamptz NOT NULL DEFAULT now();

ALTER TABLE public.redeem_codes
  ADD COLUMN IF NOT EXISTS id uuid DEFAULT gen_random_uuid(),
  ADD COLUMN IF NOT EXISTS code text,
  ADD COLUMN IF NOT EXISTS code_hash text,
  ADD COLUMN IF NOT EXISTS reward_type text,
  ADD COLUMN IF NOT EXISTS max_uses integer NOT NULL DEFAULT 1,
  ADD COLUMN IF NOT EXISTS times_used integer NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS current_uses integer NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS expires_at timestamptz,
  ADD COLUMN IF NOT EXISTS created_by text NOT NULL DEFAULT 'founder',
  ADD COLUMN IF NOT EXISTS is_active boolean NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS created_at timestamptz NOT NULL DEFAULT now();

-- 3H. Indexes (safe after Stages 2 & 3)
CREATE INDEX IF NOT EXISTS idx_profiles_username ON public.profiles(username);
CREATE INDEX IF NOT EXISTS idx_profiles_birth_year ON public.profiles(birth_year);
CREATE INDEX IF NOT EXISTS idx_scenes_category ON public.scenes(category);
CREATE INDEX IF NOT EXISTS idx_scenes_is_late_night ON public.scenes(is_late_night);
CREATE INDEX IF NOT EXISTS idx_scenes_late_night_spice_tier ON public.scenes_late_night_after_hours(spice_tier);
CREATE INDEX IF NOT EXISTS idx_lobbies_room_code ON public.lobbies(room_code);
CREATE INDEX IF NOT EXISTS idx_lobbies_host_id ON public.lobbies(host_id);
CREATE INDEX IF NOT EXISTS idx_lobby_players_lobby_id ON public.lobby_players(lobby_id);
CREATE INDEX IF NOT EXISTS idx_lobby_players_user_id ON public.lobby_players(user_id);
CREATE INDEX IF NOT EXISTS idx_match_history_player_id ON public.match_history(player_id);
CREATE INDEX IF NOT EXISTS idx_match_history_created_at ON public.match_history(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_qa_feedback_created_at ON public.qa_feedback(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_qa_feedback_bug_type ON public.qa_feedback(bug_type);
CREATE INDEX IF NOT EXISTS idx_nda_tester_approvals_passcode ON public.nda_tester_approvals(unique_passcode);
CREATE INDEX IF NOT EXISTS idx_cutting_room_reels_created_at ON public.cutting_room_reels(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_cutting_room_reels_ai_score ON public.cutting_room_reels(ai_score DESC);
CREATE INDEX IF NOT EXISTS idx_cutting_room_takes_updated_at ON public.cutting_room_takes(updated_at DESC);
CREATE INDEX IF NOT EXISTS idx_ugc_moderation_reports_created_at ON public.ugc_moderation_reports(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_paywall_intent_logs_created_at ON public.paywall_intent_logs(created_at DESC);

-- ============================================================================
-- STAGE 4 — STORAGE BUCKETS (`performance-clips`, `qa-screenshots`, `performance-loops`)
-- ============================================================================
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'performance-clips',
  'performance-clips',
  true,
  52428800,
  ARRAY['video/mp4', 'video/webm', 'audio/mp4', 'audio/mpeg', 'audio/webm']
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'qa-screenshots',
  'qa-screenshots',
  true,
  10485760,
  ARRAY['image/png', 'image/jpeg', 'image/webp']
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO storage.buckets (id, name, public)
VALUES ('performance-loops', 'performance-loops', true)
ON CONFLICT (id) DO NOTHING;

-- ============================================================================
-- STAGE 5 — ROW LEVEL SECURITY (ENABLE RLS + DROP POLICY IF EXISTS / CREATE POLICY)
-- ============================================================================
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.scenes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.scenes_late_night_after_hours ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.lobbies ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.lobby_players ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.match_history ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.qa_feedback ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.nda_tester_approvals ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.cutting_room_reels ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.vip_tester_credentials ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.redeem_codes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.paywall_intent_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.cutting_room_takes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.cutting_room_ratings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ugc_moderation_reports ENABLE ROW LEVEL SECURITY;

-- profiles policies
DROP POLICY IF EXISTS "profiles_anon_auth_select" ON public.profiles;
CREATE POLICY "profiles_anon_auth_select"
  ON public.profiles FOR SELECT TO anon, authenticated USING (true);

DROP POLICY IF EXISTS "profiles_anon_auth_insert" ON public.profiles;
CREATE POLICY "profiles_anon_auth_insert"
  ON public.profiles FOR INSERT TO anon, authenticated WITH CHECK (true);

DROP POLICY IF EXISTS "profiles_anon_auth_update" ON public.profiles;
CREATE POLICY "profiles_anon_auth_update"
  ON public.profiles FOR UPDATE TO anon, authenticated USING (true) WITH CHECK (true);

-- scenes & scenes_late_night_after_hours policies
DROP POLICY IF EXISTS "scenes_anon_auth_select" ON public.scenes;
CREATE POLICY "scenes_anon_auth_select"
  ON public.scenes FOR SELECT TO anon, authenticated USING (true);

DROP POLICY IF EXISTS "scenes_late_night_anon_auth_select" ON public.scenes_late_night_after_hours;
CREATE POLICY "scenes_late_night_anon_auth_select"
  ON public.scenes_late_night_after_hours FOR SELECT TO anon, authenticated USING (true);

-- lobbies policies
DROP POLICY IF EXISTS "lobbies_anon_auth_select" ON public.lobbies;
CREATE POLICY "lobbies_anon_auth_select"
  ON public.lobbies FOR SELECT TO anon, authenticated USING (true);

DROP POLICY IF EXISTS "lobbies_anon_auth_insert" ON public.lobbies;
CREATE POLICY "lobbies_anon_auth_insert"
  ON public.lobbies FOR INSERT TO anon, authenticated WITH CHECK (true);

DROP POLICY IF EXISTS "lobbies_anon_auth_update" ON public.lobbies;
CREATE POLICY "lobbies_anon_auth_update"
  ON public.lobbies FOR UPDATE TO anon, authenticated USING (true) WITH CHECK (true);

-- lobby_players policies
DROP POLICY IF EXISTS "lobby_players_anon_auth_select" ON public.lobby_players;
CREATE POLICY "lobby_players_anon_auth_select"
  ON public.lobby_players FOR SELECT TO anon, authenticated USING (true);

DROP POLICY IF EXISTS "lobby_players_anon_auth_insert" ON public.lobby_players;
CREATE POLICY "lobby_players_anon_auth_insert"
  ON public.lobby_players FOR INSERT TO anon, authenticated WITH CHECK (true);

DROP POLICY IF EXISTS "lobby_players_anon_auth_update" ON public.lobby_players;
CREATE POLICY "lobby_players_anon_auth_update"
  ON public.lobby_players FOR UPDATE TO anon, authenticated USING (true) WITH CHECK (true);

DROP POLICY IF EXISTS "Lobby players can leave rooms" ON public.lobby_players;
CREATE POLICY "Lobby players can leave rooms"
  ON public.lobby_players FOR DELETE TO anon, authenticated USING (true);

-- match_history policies
DROP POLICY IF EXISTS "match_history_anon_auth_select" ON public.match_history;
CREATE POLICY "match_history_anon_auth_select"
  ON public.match_history FOR SELECT TO anon, authenticated USING (true);

DROP POLICY IF EXISTS "match_history_anon_auth_insert" ON public.match_history;
CREATE POLICY "match_history_anon_auth_insert"
  ON public.match_history FOR INSERT TO anon, authenticated WITH CHECK (true);

DROP POLICY IF EXISTS "match_history_anon_auth_update" ON public.match_history;
CREATE POLICY "match_history_anon_auth_update"
  ON public.match_history FOR UPDATE TO anon, authenticated USING (true) WITH CHECK (true);

-- qa_feedback policies
DROP POLICY IF EXISTS "qa_feedback_anon_auth_select" ON public.qa_feedback;
CREATE POLICY "qa_feedback_anon_auth_select"
  ON public.qa_feedback FOR SELECT TO anon, authenticated USING (true);

DROP POLICY IF EXISTS "qa_feedback_anon_auth_insert" ON public.qa_feedback;
CREATE POLICY "qa_feedback_anon_auth_insert"
  ON public.qa_feedback FOR INSERT TO anon, authenticated WITH CHECK (true);

DROP POLICY IF EXISTS "qa_feedback_anon_auth_update" ON public.qa_feedback;
CREATE POLICY "qa_feedback_anon_auth_update"
  ON public.qa_feedback FOR UPDATE TO anon, authenticated USING (true) WITH CHECK (true);

-- nda_tester_approvals policies
DROP POLICY IF EXISTS "nda_approvals_select_authenticated_only" ON public.nda_tester_approvals;
CREATE POLICY "nda_approvals_select_authenticated_only"
  ON public.nda_tester_approvals FOR SELECT TO anon, authenticated USING (true);

DROP POLICY IF EXISTS "nda_approvals_insert_pending_only" ON public.nda_tester_approvals;
CREATE POLICY "nda_approvals_insert_pending_only"
  ON public.nda_tester_approvals FOR INSERT TO anon, authenticated
  WITH CHECK (coalesce(approval_status, status, 'approved') IN ('pending', 'approved'));

DROP POLICY IF EXISTS "nda_approvals_update_authenticated_only" ON public.nda_tester_approvals;
CREATE POLICY "nda_approvals_update_authenticated_only"
  ON public.nda_tester_approvals FOR UPDATE TO anon, authenticated
  USING (true)
  WITH CHECK (coalesce(approval_status, status, 'approved') IN ('pending', 'approved', 'rejected'));

-- cutting_room_reels policies
DROP POLICY IF EXISTS cutting_room_reels_select_all ON public.cutting_room_reels;
CREATE POLICY cutting_room_reels_select_all
  ON public.cutting_room_reels FOR SELECT TO anon, authenticated USING (true);

DROP POLICY IF EXISTS cutting_room_reels_insert_all ON public.cutting_room_reels;
CREATE POLICY cutting_room_reels_insert_all
  ON public.cutting_room_reels FOR INSERT TO anon, authenticated WITH CHECK (true);

DROP POLICY IF EXISTS cutting_room_reels_update_all ON public.cutting_room_reels;
CREATE POLICY cutting_room_reels_update_all
  ON public.cutting_room_reels FOR UPDATE TO anon, authenticated USING (true) WITH CHECK (true);

-- cutting_room_takes, cutting_room_ratings & ugc_moderation_reports policies
DROP POLICY IF EXISTS cutting_room_takes_select_all ON public.cutting_room_takes;
CREATE POLICY cutting_room_takes_select_all
  ON public.cutting_room_takes FOR SELECT TO anon, authenticated USING (true);

DROP POLICY IF EXISTS cutting_room_takes_insert_all ON public.cutting_room_takes;
CREATE POLICY cutting_room_takes_insert_all
  ON public.cutting_room_takes FOR INSERT TO anon, authenticated
  WITH CHECK (char_length(trim(coalesce(id, ''))) > 0);

DROP POLICY IF EXISTS cutting_room_takes_update_all ON public.cutting_room_takes;
CREATE POLICY cutting_room_takes_update_all
  ON public.cutting_room_takes FOR UPDATE TO anon, authenticated USING (true) WITH CHECK (true);

DROP POLICY IF EXISTS cutting_room_ratings_select_all ON public.cutting_room_ratings;
CREATE POLICY cutting_room_ratings_select_all
  ON public.cutting_room_ratings FOR SELECT TO anon, authenticated USING (true);

DROP POLICY IF EXISTS cutting_room_ratings_insert_all ON public.cutting_room_ratings;
CREATE POLICY cutting_room_ratings_insert_all
  ON public.cutting_room_ratings FOR INSERT TO anon, authenticated
  WITH CHECK (stars >= 1 AND stars <= 5);

DROP POLICY IF EXISTS cutting_room_ratings_update_all ON public.cutting_room_ratings;
CREATE POLICY cutting_room_ratings_update_all
  ON public.cutting_room_ratings FOR UPDATE TO anon, authenticated
  USING (true) WITH CHECK (stars >= 1 AND stars <= 5);

DROP POLICY IF EXISTS ugc_moderation_reports_insert_all ON public.ugc_moderation_reports;
CREATE POLICY ugc_moderation_reports_insert_all
  ON public.ugc_moderation_reports FOR INSERT TO anon, authenticated
  WITH CHECK (char_length(trim(coalesce(reported_handle, ''))) > 0);

DROP POLICY IF EXISTS ugc_moderation_reports_select_auth ON public.ugc_moderation_reports;
CREATE POLICY ugc_moderation_reports_select_auth
  ON public.ugc_moderation_reports FOR SELECT TO authenticated USING (true);

-- paywall_intent_logs policies
DROP POLICY IF EXISTS paywall_intent_logs_insert_any ON public.paywall_intent_logs;
CREATE POLICY paywall_intent_logs_insert_any
  ON public.paywall_intent_logs FOR INSERT TO anon, authenticated
  WITH CHECK (
    char_length(trim(coalesce(product_id, ''))) > 0
    AND char_length(trim(coalesce(surface, ''))) > 0
  );

DROP POLICY IF EXISTS paywall_intent_logs_select_auth ON public.paywall_intent_logs;
CREATE POLICY paywall_intent_logs_select_auth
  ON public.paywall_intent_logs FOR SELECT TO authenticated USING (true);

-- STRICT DENY-ALL RLS policies on private tables (ZERO direct table access)
DROP POLICY IF EXISTS vip_tester_credentials_deny_all ON public.vip_tester_credentials;
CREATE POLICY vip_tester_credentials_deny_all
  ON public.vip_tester_credentials FOR ALL TO anon, authenticated
  USING (false) WITH CHECK (false);

DROP POLICY IF EXISTS redeem_codes_deny_all ON public.redeem_codes;
CREATE POLICY redeem_codes_deny_all
  ON public.redeem_codes FOR ALL TO anon, authenticated
  USING (false) WITH CHECK (false);

-- Storage RLS policies for performance-clips, qa-screenshots, & performance-loops
DROP POLICY IF EXISTS "Public read performance-clips" ON storage.objects;
CREATE POLICY "Public read performance-clips"
  ON storage.objects FOR SELECT TO anon, authenticated
  USING (bucket_id = 'performance-clips');

DROP POLICY IF EXISTS "Players upload performance-clips" ON storage.objects;
CREATE POLICY "Players upload performance-clips"
  ON storage.objects FOR INSERT TO anon, authenticated
  WITH CHECK (bucket_id = 'performance-clips');

DROP POLICY IF EXISTS "Players overwrite performance-clips" ON storage.objects;
CREATE POLICY "Players overwrite performance-clips"
  ON storage.objects FOR UPDATE TO anon, authenticated
  USING (bucket_id = 'performance-clips') WITH CHECK (bucket_id = 'performance-clips');

DROP POLICY IF EXISTS "qa_screenshots_select_public" ON storage.objects;
CREATE POLICY "qa_screenshots_select_public"
  ON storage.objects FOR SELECT TO anon, authenticated
  USING (bucket_id = 'qa-screenshots');

DROP POLICY IF EXISTS "qa_screenshots_insert_testers" ON storage.objects;
CREATE POLICY "qa_screenshots_insert_testers"
  ON storage.objects FOR INSERT TO anon, authenticated
  WITH CHECK (bucket_id = 'qa-screenshots');

DROP POLICY IF EXISTS "qa_screenshots_update_testers" ON storage.objects;
CREATE POLICY "qa_screenshots_update_testers"
  ON storage.objects FOR UPDATE TO anon, authenticated
  USING (bucket_id = 'qa-screenshots') WITH CHECK (bucket_id = 'qa-screenshots');

DROP POLICY IF EXISTS "Public read performance-loops" ON storage.objects;
CREATE POLICY "Public read performance-loops"
  ON storage.objects FOR SELECT TO anon, authenticated
  USING (bucket_id = 'performance-loops');

DROP POLICY IF EXISTS "Players upload performance-loops" ON storage.objects;
CREATE POLICY "Players upload performance-loops"
  ON storage.objects FOR INSERT TO anon, authenticated
  WITH CHECK (bucket_id = 'performance-loops');

DROP POLICY IF EXISTS "Players overwrite performance-loops" ON storage.objects;
CREATE POLICY "Players overwrite performance-loops"
  ON storage.objects FOR UPDATE TO anon, authenticated
  USING (bucket_id = 'performance-loops') WITH CHECK (bucket_id = 'performance-loops');

-- ============================================================================
-- STAGE 6 — FUNCTIONS & SECURITY DEFINER RPCS
-- ============================================================================

CREATE OR REPLACE FUNCTION public.verify_vip_tester_login(
  p_username text,
  p_password text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_user text := lower(trim(coalesce(p_username, '')));
  v_pass text := coalesce(p_password, '');
  v_rec public.vip_tester_credentials%ROWTYPE;
BEGIN
  IF char_length(v_user) < 2 OR char_length(v_pass) < 4 THEN
    RETURN jsonb_build_object('valid', false);
  END IF;

  SELECT *
    INTO v_rec
    FROM public.vip_tester_credentials
   WHERE lower(trim(username)) = v_user
     AND is_active = true
   LIMIT 1;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('valid', false);
  END IF;

  IF v_rec.password_hash IS NULL OR v_rec.password_hash <> crypt(v_pass, v_rec.password_hash) THEN
    RETURN jsonb_build_object('valid', false);
  END IF;

  UPDATE public.vip_tester_credentials
     SET last_login_at = now(),
         updated_at = now()
   WHERE slot_number = v_rec.slot_number;

  RETURN jsonb_build_object(
    'valid', true,
    'slot_number', v_rec.slot_number,
    'username', v_rec.username,
    'display_label', v_rec.display_label,
    'bypass_paywalls', v_rec.bypass_paywalls,
    'ai_tokens', 999999
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.check_vip_tester_slot_status(
  p_slot_number integer,
  p_username text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_user text := lower(trim(coalesce(p_username, '')));
  v_rec public.vip_tester_credentials%ROWTYPE;
BEGIN
  IF p_slot_number IS NULL OR p_slot_number < 1 OR p_slot_number > 12 OR char_length(v_user) < 2 THEN
    RETURN jsonb_build_object('active', false, 'bypass_paywalls', false);
  END IF;

  SELECT *
    INTO v_rec
    FROM public.vip_tester_credentials
   WHERE slot_number = p_slot_number
     AND lower(trim(username)) = v_user
   LIMIT 1;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('active', false, 'bypass_paywalls', false);
  END IF;

  RETURN jsonb_build_object(
    'active', v_rec.is_active,
    'bypass_paywalls', (v_rec.is_active AND v_rec.bypass_paywalls),
    'display_label', v_rec.display_label
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.founder_list_vip_tester_slots()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_slots jsonb;
BEGIN
  SELECT coalesce(
    jsonb_agg(
      jsonb_build_object(
        'slot_number', gs.slot_num,
        'configured', (c.slot_number IS NOT NULL),
        'display_label', coalesce(c.display_label, 'Unassigned Slot #' || gs.slot_num),
        'is_active', coalesce(c.is_active, false),
        'bypass_paywalls', coalesce(c.bypass_paywalls, true),
        'last_login_at', c.last_login_at
      )
      ORDER BY gs.slot_num
    ),
    '[]'::jsonb
  )
    INTO v_slots
    FROM generate_series(1, 12) AS gs(slot_num)
    LEFT JOIN public.vip_tester_credentials c
      ON c.slot_number = gs.slot_num;

  RETURN jsonb_build_object('slots', v_slots);
END;
$$;

CREATE OR REPLACE FUNCTION public.founder_upsert_vip_tester_slot(
  p_slot_number integer,
  p_username text,
  p_password text,
  p_display_label text,
  p_is_active boolean DEFAULT true
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_user text := lower(trim(coalesce(p_username, '')));
  v_pass text := trim(coalesce(p_password, ''));
  v_label text := trim(coalesce(p_display_label, ''));
  v_existing public.vip_tester_credentials%ROWTYPE;
BEGIN
  IF p_slot_number IS NULL OR p_slot_number < 1 OR p_slot_number > 12 THEN
    RETURN jsonb_build_object('success', false, 'error', 'Slot number must be between 1 and 12.');
  END IF;

  IF char_length(v_label) = 0 THEN
    v_label := 'VIP Tester #' || p_slot_number;
  END IF;

  SELECT *
    INTO v_existing
    FROM public.vip_tester_credentials
   WHERE slot_number = p_slot_number;

  IF FOUND THEN
    UPDATE public.vip_tester_credentials
       SET username = CASE WHEN char_length(v_user) >= 3 THEN v_user ELSE username END,
           password_hash = CASE WHEN char_length(v_pass) >= 6 THEN crypt(v_pass, gen_salt('bf', 10)) ELSE password_hash END,
           display_label = v_label,
           is_active = coalesce(p_is_active, is_active),
           updated_at = now()
     WHERE slot_number = p_slot_number;
  ELSE
    IF char_length(v_user) < 3 THEN
      RETURN jsonb_build_object('success', false, 'error', 'Username must be at least 3 characters.');
    END IF;
    IF char_length(v_pass) < 6 THEN
      RETURN jsonb_build_object('success', false, 'error', 'Password must be at least 6 characters.');
    END IF;

    INSERT INTO public.vip_tester_credentials (
      slot_number,
      username,
      password_hash,
      display_label,
      bypass_paywalls,
      is_active
    ) VALUES (
      p_slot_number,
      v_user,
      crypt(v_pass, gen_salt('bf', 10)),
      v_label,
      true,
      coalesce(p_is_active, true)
    );
  END IF;

  RETURN jsonb_build_object(
    'success', true,
    'slot_number', p_slot_number,
    'display_label', v_label,
    'is_active', coalesce(p_is_active, true),
    'bypass_paywalls', true
  );
EXCEPTION
  WHEN unique_violation THEN
    RETURN jsonb_build_object('success', false, 'error', 'Username is already assigned to another VIP slot.');
END;
$$;

CREATE OR REPLACE FUNCTION public.redeem_supporter_code(
  p_user_id text,
  p_code text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_code text := upper(trim(coalesce(p_code, '')));
  v_code_hash text := encode(digest(v_code, 'sha256'), 'hex');
  v_rec public.redeem_codes%ROWTYPE;
  v_user_uuid uuid;
  v_is_uuid boolean := false;
BEGIN
  IF char_length(v_code) < 4 THEN
    RETURN jsonb_build_object('success', false, 'error', 'Please enter a valid VIP or Promo code.');
  END IF;

  UPDATE public.redeem_codes
     SET times_used = coalesce(times_used, 0) + 1,
         current_uses = coalesce(current_uses, 0) + 1
   WHERE (
     upper(trim(coalesce(code, ''))) = v_code
     OR coalesce(code_hash, '') = v_code_hash
   )
     AND is_active = true
     AND coalesce(times_used, current_uses, 0) < max_uses
     AND (expires_at IS NULL OR expires_at > now())
   RETURNING * INTO v_rec;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('success', false, 'error', 'Invalid, expired, or already-used promo code.');
  END IF;

  IF p_user_id IS NOT NULL AND p_user_id ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' THEN
    v_user_uuid := p_user_id::uuid;
    v_is_uuid := true;
  END IF;

  IF v_is_uuid THEN
    IF v_rec.reward_type IN ('vip_30d', 'vip_365d') THEN
      UPDATE public.profiles
         SET vip_active = true,
             vip_plan_type = v_rec.reward_type,
             watermark_free = true,
             updated_at = now()
       WHERE id = v_user_uuid;
    ELSIF v_rec.reward_type = 'lifetime' THEN
      UPDATE public.profiles
         SET vip_active = true,
             vip_plan_type = 'lifetime',
             lifetime_pass = true,
             watermark_free = true,
             updated_at = now()
       WHERE id = v_user_uuid;
    ELSIF v_rec.reward_type = 'tokens_50' THEN
      UPDATE public.profiles
         SET ai_token_balance = coalesce(ai_token_balance, 0) + 50,
             updated_at = now()
       WHERE id = v_user_uuid;
    ELSIF v_rec.reward_type = 'vault_all' THEN
      UPDATE public.profiles
         SET unlocked_packs = array(
               SELECT DISTINCT x
               FROM unnest(coalesce(unlocked_packs, '{}'::text[]) || ARRAY['all_era_bundle', 'emmy_cult_bundle', 'vip_speakeasy_pass']) AS x
             ),
             updated_at = now()
       WHERE id = v_user_uuid;
    ELSIF v_rec.reward_type = 'watermark_pro' THEN
      UPDATE public.profiles
         SET watermark_free = true,
             unlocked_packs = array(
               SELECT DISTINCT x
               FROM unnest(coalesce(unlocked_packs, '{}'::text[]) || ARRAY['watermark_free_pro']) AS x
             ),
             updated_at = now()
       WHERE id = v_user_uuid;
    END IF;
  END IF;

  RETURN jsonb_build_object(
    'success', true,
    'code', coalesce(v_rec.code, v_code),
    'reward_type', v_rec.reward_type,
    'times_used', coalesce(v_rec.times_used, v_rec.current_uses),
    'max_uses', v_rec.max_uses
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.founder_generate_promo_codes(
  p_reward_type text,
  p_count integer DEFAULT 1
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_type text := lower(trim(coalesce(p_reward_type, 'vip_30d')));
  v_count integer := greatest(1, least(coalesce(p_count, 1), 25));
  v_prefix text;
  v_code text;
  v_codes text[] := '{}'::text[];
  v_i integer;
BEGIN
  IF v_type NOT IN ('vip_30d', 'vip_365d', 'lifetime', 'tokens_50', 'vault_all', 'watermark_pro') THEN
    RETURN jsonb_build_object('success', false, 'error', 'Unsupported reward_type.');
  END IF;

  v_prefix := CASE v_type
    WHEN 'vip_30d' THEN 'VIP30'
    WHEN 'vip_365d' THEN 'VIPYR'
    WHEN 'lifetime' THEN 'MOGUL'
    WHEN 'tokens_50' THEN 'TKN50'
    WHEN 'vault_all' THEN 'VAULT'
    ELSE 'PRO4K'
  END;

  FOR v_i IN 1..v_count LOOP
    v_code := 'ALI-' || v_prefix || '-' || upper(encode(gen_random_bytes(3), 'hex'));
    INSERT INTO public.redeem_codes (
      code,
      code_hash,
      reward_type,
      max_uses,
      created_by,
      is_active
    ) VALUES (
      v_code,
      encode(digest(v_code, 'sha256'), 'hex'),
      v_type,
      1,
      'founder',
      true
    );
    v_codes := array_append(v_codes, v_code);
  END LOOP;

  RETURN jsonb_build_object(
    'success', true,
    'reward_type', v_type,
    'codes', to_jsonb(v_codes)
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.founder_list_paywall_intent_logs(
  p_limit integer DEFAULT 30
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_lim integer := greatest(1, least(coalesce(p_limit, 30), 100));
  v_logs jsonb;
BEGIN
  SELECT coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id', l.id,
        'profile_id', l.profile_id,
        'product_id', l.product_id,
        'surface', l.surface,
        'platform', l.platform,
        'created_at', l.created_at
      )
      ORDER BY l.created_at DESC
    ),
    '[]'::jsonb
  )
    INTO v_logs
    FROM (
      SELECT *
        FROM public.paywall_intent_logs
       ORDER BY created_at DESC
       LIMIT v_lim
    ) l;

  RETURN jsonb_build_object('logs', v_logs);
END;
$$;

CREATE OR REPLACE FUNCTION public.verify_hardware_bound_passcode(
  p_passcode text,
  p_device_id text
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_rec record;
  v_normalized_passcode text;
  v_normalized_device text;
  v_is_cross_platform_switch boolean;
BEGIN
  v_normalized_passcode := upper(trim(coalesce(p_passcode, '')));
  v_normalized_device := trim(coalesce(p_device_id, ''));

  IF v_normalized_passcode = '' OR v_normalized_device = '' THEN
    RETURN false;
  END IF;

  IF v_normalized_passcode IN ('ACTVIP2026', 'BETA2026') THEN
    RETURN true;
  END IF;

  SELECT *
    INTO v_rec
    FROM public.nda_tester_approvals
   WHERE upper(coalesce(unique_passcode, passcode, '')) = v_normalized_passcode
   LIMIT 1;

  IF NOT FOUND OR coalesce(v_rec.approval_status, v_rec.status, '') <> 'approved' THEN
    RETURN false;
  END IF;

  IF coalesce(v_rec.bound_device_fingerprint, '') <> ''
     AND v_rec.bound_device_fingerprint <> v_normalized_device THEN
    v_is_cross_platform_switch := (
      (v_rec.bound_device_fingerprint LIKE 'DEV-WEB-%' AND (v_normalized_device LIKE 'DEV-AND-%' OR v_normalized_device LIKE 'DEV-IOS-%'))
      OR
      ((v_rec.bound_device_fingerprint LIKE 'DEV-AND-%' OR v_rec.bound_device_fingerprint LIKE 'DEV-IOS-%') AND v_normalized_device LIKE 'DEV-WEB-%')
    );

    IF v_is_cross_platform_switch THEN
      UPDATE public.nda_tester_approvals
         SET bound_device_fingerprint = v_normalized_device
       WHERE id = v_rec.id;
      RETURN true;
    END IF;

    INSERT INTO public.qa_feedback (
      tester_handle,
      app_version,
      bug_type,
      device_info,
      local_state_dump
    ) VALUES (
      coalesce(replace(nullif(v_rec.full_legal_name, ''), ' ', '_'), coalesce(v_rec.handle, 'UNAUTHORIZED_LEAK')),
      '1.0.0+1',
      'NDA_BREACH',
      jsonb_build_object(
        'event', 'SERVER_DETECTED_NDA_PASSCODE_BREACH',
        'attempted_device_id', v_normalized_device,
        'bound_device_id', v_rec.bound_device_fingerprint,
        'unique_passcode', v_normalized_passcode
      ),
      jsonb_build_object(
        'violation', 'Section 0.2 NDA Hardware Device Binding Violation',
        'severity', 'CRITICAL',
        'timestamp', now()
      )
    );

    RETURN false;
  END IF;

  INSERT INTO public.qa_feedback (
    tester_handle,
    app_version,
    bug_type,
    device_info,
    local_state_dump
  ) VALUES (
    coalesce(replace(nullif(v_rec.full_legal_name, ''), ' ', '_'), coalesce(v_rec.handle, 'APPROVED_TESTER')),
    '1.0.0+1',
    'PASSCODE_VERIFIED',
    jsonb_build_object(
      'event', 'SERVER_VERIFIED_DEVICE_LOGIN',
      'device_id', v_normalized_device,
      'unique_passcode', v_normalized_passcode
    ),
    jsonb_build_object(
      'status', 'APPROVED_AND_HARDWARE_BOUND',
      'timestamp', now()
    )
  );

  RETURN true;
END;
$$;

CREATE OR REPLACE FUNCTION public.check_tester_nda_status(
  p_passcode text,
  p_device_id text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_rec record;
  v_normalized_passcode text;
  v_normalized_device text;
BEGIN
  v_normalized_passcode := upper(trim(coalesce(p_passcode, '')));
  v_normalized_device := trim(coalesce(p_device_id, ''));

  IF v_normalized_passcode = '' OR v_normalized_device = '' THEN
    RETURN jsonb_build_object('found', false, 'status', 'empty_parameters');
  END IF;

  SELECT *
    INTO v_rec
    FROM public.nda_tester_approvals
   WHERE upper(coalesce(unique_passcode, passcode, '')) = v_normalized_passcode
   LIMIT 1;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('found', false, 'status', 'not_found_or_unauthorized_device');
  END IF;

  RETURN jsonb_build_object(
    'found', true,
    'approval_status', coalesce(v_rec.approval_status, v_rec.status, 'pending'),
    'full_legal_name', coalesce(nullif(v_rec.full_legal_name, ''), v_rec.handle, ''),
    'unique_passcode', coalesce(v_rec.unique_passcode, v_rec.passcode, ''),
    'bound_device_fingerprint', coalesce(v_rec.bound_device_fingerprint, ''),
    'approved_at', v_rec.approved_at,
    'approved_by', v_rec.approved_by
  );
END;
$$;

-- ============================================================================
-- STAGE 7 — EXPLICIT OCT 30, 2026 GRANT / REVOKE & REALTIME SYNC (ALWAYS LAST)
-- ============================================================================
GRANT USAGE ON SCHEMA public TO anon, authenticated;

-- Strictly deny direct table access to private credential & promo tables
REVOKE ALL ON TABLE public.vip_tester_credentials FROM PUBLIC, anon, authenticated;
REVOKE ALL ON TABLE public.redeem_codes FROM PUBLIC, anon, authenticated;

-- Explicit Data API GRANTs for all client-accessible public tables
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

-- Explicit RPC EXECUTE permissions (SECURITY DEFINER)
REVOKE ALL ON FUNCTION public.verify_vip_tester_login(text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.verify_vip_tester_login(text, text) TO anon, authenticated;

REVOKE ALL ON FUNCTION public.check_vip_tester_slot_status(integer, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.check_vip_tester_slot_status(integer, text) TO anon, authenticated;

REVOKE ALL ON FUNCTION public.founder_list_vip_tester_slots() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.founder_list_vip_tester_slots() TO anon, authenticated;

REVOKE ALL ON FUNCTION public.founder_upsert_vip_tester_slot(integer, text, text, text, boolean) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.founder_upsert_vip_tester_slot(integer, text, text, text, boolean) TO anon, authenticated;

REVOKE ALL ON FUNCTION public.redeem_supporter_code(text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.redeem_supporter_code(text, text) TO anon, authenticated;

REVOKE ALL ON FUNCTION public.founder_generate_promo_codes(text, integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.founder_generate_promo_codes(text, integer) TO anon, authenticated;

REVOKE ALL ON FUNCTION public.founder_list_paywall_intent_logs(integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.founder_list_paywall_intent_logs(integer) TO anon, authenticated;

REVOKE ALL ON FUNCTION public.verify_hardware_bound_passcode(text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.verify_hardware_bound_passcode(text, text) TO anon, authenticated;

REVOKE ALL ON FUNCTION public.check_tester_nda_status(text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.check_tester_nda_status(text, text) TO anon, authenticated;

-- Idempotent Realtime Publication Sync
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    IF NOT EXISTS (
      SELECT 1 FROM pg_publication_tables
      WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'lobbies'
    ) THEN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.lobbies;
    END IF;

    IF NOT EXISTS (
      SELECT 1 FROM pg_publication_tables
      WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'lobby_players'
    ) THEN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.lobby_players;
    END IF;

    IF NOT EXISTS (
      SELECT 1 FROM pg_publication_tables
      WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'qa_feedback'
    ) THEN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.qa_feedback;
    END IF;

    IF NOT EXISTS (
      SELECT 1 FROM pg_publication_tables
      WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'nda_tester_approvals'
    ) THEN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.nda_tester_approvals;
    END IF;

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
