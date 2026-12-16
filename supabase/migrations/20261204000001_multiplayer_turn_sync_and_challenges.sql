-- ============================================================================
-- ACT LIKE IT — Online Multiplayer Turn Sync, Automated Dressing Room &
--               Live Studio Lot Direct Player Challenges
-- Migration: 20261204000001_multiplayer_turn_sync_and_challenges.sql
-- Project Ref: tcflglijmtegujkuzcyn
-- Strict Stage 1–7 Ordering · 100% Additive & Idempotent · CLI v3 Compliant
-- ============================================================================

-- ----------------------------------------------------------------------------
-- STAGE 1 — REQUIRED EXTENSIONS
-- ----------------------------------------------------------------------------
CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- ----------------------------------------------------------------------------
-- STAGE 2 — CREATE TABLES IF NOT EXISTS (BEFORE ANY ALTER, INDEX, POLICY, GRANT)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.profiles (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  username text UNIQUE NOT NULL,
  email text,
  display_name text,
  avatar_id text NOT NULL DEFAULT 'the_method_actor',
  stage_handle text,
  career_rank text NOT NULL DEFAULT 'STUDIO NEWCOMER',
  academy_wins integer NOT NULL DEFAULT 0,
  total_matches integer NOT NULL DEFAULT 0,
  best_score double precision NOT NULL DEFAULT 0,
  ai_token_balance integer NOT NULL DEFAULT 25,
  character_upgrades jsonb NOT NULL DEFAULT '{}'::jsonb,
  facial_baseline jsonb,
  voice_baseline jsonb,
  story_progress jsonb NOT NULL DEFAULT '{}'::jsonb,
  onboarding_completed boolean NOT NULL DEFAULT false,
  is_looking_for_match boolean DEFAULT false,
  last_online_at timestamptz DEFAULT now(),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.lobbies (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  room_code text UNIQUE NOT NULL,
  host_id text NOT NULL,
  status text NOT NULL DEFAULT 'waiting',
  mode text NOT NULL DEFAULT 'solo_spotlight',
  scene_id text,
  ai_judging_enabled boolean NOT NULL DEFAULT true,
  peer_judging_enabled boolean NOT NULL DEFAULT false,
  social_judging_enabled boolean NOT NULL DEFAULT false,
  current_round integer DEFAULT 1,
  active_turn_index integer DEFAULT 0,
  active_actor_profile_id text,
  active_stage_step text DEFAULT 'ready_green_room',
  turn_order_json jsonb DEFAULT '[]'::jsonb,
  step_updated_at timestamptz DEFAULT now(),
  settings jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.lobby_players (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  lobby_id uuid REFERENCES public.lobbies(id) ON DELETE CASCADE,
  user_id text NOT NULL,
  profile_id text,
  username text NOT NULL DEFAULT 'Actor',
  stage_handle text,
  avatar_id text NOT NULL DEFAULT 'the_method_actor',
  platform text DEFAULT 'ANDROID',
  turn_order integer DEFAULT 0,
  player_step text DEFAULT 'ready_green_room',
  has_finished_turn boolean DEFAULT false,
  round_score numeric(5,2),
  last_seen_at timestamptz DEFAULT now(),
  is_ready boolean NOT NULL DEFAULT false,
  is_host boolean NOT NULL DEFAULT false,
  score double precision NOT NULL DEFAULT 0,
  joined_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.player_challenges (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  challenger_profile_id text NOT NULL,
  challenger_handle text NOT NULL,
  challenger_avatar_id text,
  challenger_platform text DEFAULT 'ANDROID',
  target_profile_id text NOT NULL,
  target_handle text NOT NULL,
  room_code text NOT NULL,
  match_mode text NOT NULL DEFAULT 'duet'
    CHECK (match_mode IN ('duet', 'turn_duel', 'ensemble')),
  scene_category text DEFAULT 'random',
  enable_curveball boolean DEFAULT true,
  enable_stone_faced boolean DEFAULT false,
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'accepted', 'declined', 'expired', 'cancelled')),
  expires_at timestamptz NOT NULL DEFAULT (now() + interval '60 seconds'),
  created_at timestamptz DEFAULT now(),
  updated_at timestamptz DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.actor_friendships (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_profile_id text NOT NULL,
  friend_profile_id text NOT NULL,
  friend_handle text NOT NULL,
  friend_avatar_id text,
  created_at timestamptz DEFAULT now(),
  UNIQUE (owner_profile_id, friend_profile_id)
);

-- ----------------------------------------------------------------------------
-- STAGE 3 — ADDITIVE COLUMNS ON ALL TABLES (BEFORE ANY INDEX, POLICY, OR RPC)
-- ----------------------------------------------------------------------------
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS username text,
  ADD COLUMN IF NOT EXISTS email text,
  ADD COLUMN IF NOT EXISTS display_name text,
  ADD COLUMN IF NOT EXISTS avatar_id text NOT NULL DEFAULT 'the_method_actor',
  ADD COLUMN IF NOT EXISTS stage_handle text,
  ADD COLUMN IF NOT EXISTS career_rank text NOT NULL DEFAULT 'STUDIO NEWCOMER',
  ADD COLUMN IF NOT EXISTS is_looking_for_match boolean DEFAULT false,
  ADD COLUMN IF NOT EXISTS last_online_at timestamptz DEFAULT now(),
  ADD COLUMN IF NOT EXISTS updated_at timestamptz NOT NULL DEFAULT now();

ALTER TABLE public.lobbies
  ADD COLUMN IF NOT EXISTS room_code text,
  ADD COLUMN IF NOT EXISTS host_id text,
  ADD COLUMN IF NOT EXISTS status text NOT NULL DEFAULT 'waiting',
  ADD COLUMN IF NOT EXISTS mode text NOT NULL DEFAULT 'solo_spotlight',
  ADD COLUMN IF NOT EXISTS scene_id text,
  ADD COLUMN IF NOT EXISTS ai_judging_enabled boolean NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS peer_judging_enabled boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS social_judging_enabled boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS current_round integer DEFAULT 1,
  ADD COLUMN IF NOT EXISTS active_turn_index integer DEFAULT 0,
  ADD COLUMN IF NOT EXISTS active_actor_profile_id text,
  ADD COLUMN IF NOT EXISTS active_stage_step text DEFAULT 'ready_green_room',
  ADD COLUMN IF NOT EXISTS turn_order_json jsonb DEFAULT '[]'::jsonb,
  ADD COLUMN IF NOT EXISTS step_updated_at timestamptz DEFAULT now(),
  ADD COLUMN IF NOT EXISTS settings jsonb NOT NULL DEFAULT '{}'::jsonb,
  ADD COLUMN IF NOT EXISTS updated_at timestamptz NOT NULL DEFAULT now();

ALTER TABLE public.lobby_players
  ADD COLUMN IF NOT EXISTS lobby_id uuid REFERENCES public.lobbies(id) ON DELETE CASCADE,
  ADD COLUMN IF NOT EXISTS user_id text,
  ADD COLUMN IF NOT EXISTS profile_id text,
  ADD COLUMN IF NOT EXISTS username text NOT NULL DEFAULT 'Actor',
  ADD COLUMN IF NOT EXISTS stage_handle text,
  ADD COLUMN IF NOT EXISTS avatar_id text NOT NULL DEFAULT 'the_method_actor',
  ADD COLUMN IF NOT EXISTS platform text DEFAULT 'ANDROID',
  ADD COLUMN IF NOT EXISTS turn_order integer DEFAULT 0,
  ADD COLUMN IF NOT EXISTS player_step text DEFAULT 'ready_green_room',
  ADD COLUMN IF NOT EXISTS has_finished_turn boolean DEFAULT false,
  ADD COLUMN IF NOT EXISTS round_score numeric(5,2),
  ADD COLUMN IF NOT EXISTS last_seen_at timestamptz DEFAULT now(),
  ADD COLUMN IF NOT EXISTS is_ready boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS is_host boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS score double precision NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS joined_at timestamptz NOT NULL DEFAULT now();

ALTER TABLE public.player_challenges
  ADD COLUMN IF NOT EXISTS challenger_profile_id text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS challenger_handle text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS challenger_avatar_id text,
  ADD COLUMN IF NOT EXISTS challenger_platform text DEFAULT 'ANDROID',
  ADD COLUMN IF NOT EXISTS target_profile_id text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS target_handle text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS room_code text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS match_mode text NOT NULL DEFAULT 'duet',
  ADD COLUMN IF NOT EXISTS scene_category text DEFAULT 'random',
  ADD COLUMN IF NOT EXISTS enable_curveball boolean DEFAULT true,
  ADD COLUMN IF NOT EXISTS enable_stone_faced boolean DEFAULT false,
  ADD COLUMN IF NOT EXISTS status text NOT NULL DEFAULT 'pending',
  ADD COLUMN IF NOT EXISTS expires_at timestamptz NOT NULL DEFAULT (now() + interval '60 seconds'),
  ADD COLUMN IF NOT EXISTS created_at timestamptz DEFAULT now(),
  ADD COLUMN IF NOT EXISTS updated_at timestamptz DEFAULT now();

ALTER TABLE public.actor_friendships
  ADD COLUMN IF NOT EXISTS owner_profile_id text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS friend_profile_id text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS friend_handle text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS friend_avatar_id text,
  ADD COLUMN IF NOT EXISTS created_at timestamptz DEFAULT now();

-- ----------------------------------------------------------------------------
-- STAGE 4 — INDEXES (CREATE INDEX IF NOT EXISTS)
-- ----------------------------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_player_challenges_target_status_expires
  ON public.player_challenges (target_profile_id, status, expires_at);

CREATE INDEX IF NOT EXISTS idx_player_challenges_challenger
  ON public.player_challenges (challenger_profile_id);

CREATE INDEX IF NOT EXISTS idx_actor_friendships_owner
  ON public.actor_friendships (owner_profile_id);

CREATE INDEX IF NOT EXISTS idx_lobby_players_lobby_turn_order
  ON public.lobby_players (lobby_id, turn_order);

CREATE INDEX IF NOT EXISTS idx_profiles_looking_for_match_online
  ON public.profiles (is_looking_for_match, last_online_at DESC);

-- ----------------------------------------------------------------------------
-- STAGE 5 — REALTIME PUBLICATION, RLS POLICIES & SAFE PUBLIC SEARCH RPC
-- ----------------------------------------------------------------------------
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    BEGIN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.lobbies;
    EXCEPTION
      WHEN duplicate_object THEN NULL;
    END;

    BEGIN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.lobby_players;
    EXCEPTION
      WHEN duplicate_object THEN NULL;
    END;

    BEGIN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.player_challenges;
    EXCEPTION
      WHEN duplicate_object THEN NULL;
    END;
  END IF;
END $$;

-- RLS for public.player_challenges
ALTER TABLE public.player_challenges ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS player_challenges_select_all ON public.player_challenges;
CREATE POLICY player_challenges_select_all
  ON public.player_challenges
  FOR SELECT
  TO anon, authenticated
  USING (true);

DROP POLICY IF EXISTS player_challenges_insert_valid ON public.player_challenges;
CREATE POLICY player_challenges_insert_valid
  ON public.player_challenges
  FOR INSERT
  TO anon, authenticated
  WITH CHECK (
    char_length(trim(coalesce(challenger_profile_id, ''))) > 0
    AND char_length(trim(coalesce(target_profile_id, ''))) > 0
    AND char_length(trim(coalesce(room_code, ''))) = 6
    AND challenger_profile_id <> target_profile_id
  );

DROP POLICY IF EXISTS player_challenges_update_valid ON public.player_challenges;
CREATE POLICY player_challenges_update_valid
  ON public.player_challenges
  FOR UPDATE
  TO anon, authenticated
  USING (true)
  WITH CHECK (
    status IN ('pending', 'accepted', 'declined', 'expired', 'cancelled')
  );

DROP POLICY IF EXISTS player_challenges_delete_valid ON public.player_challenges;
CREATE POLICY player_challenges_delete_valid
  ON public.player_challenges
  FOR DELETE
  TO anon, authenticated
  USING (true);

-- RLS for public.actor_friendships
ALTER TABLE public.actor_friendships ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS actor_friendships_select_all ON public.actor_friendships;
CREATE POLICY actor_friendships_select_all
  ON public.actor_friendships
  FOR SELECT
  TO anon, authenticated
  USING (true);

DROP POLICY IF EXISTS actor_friendships_insert_valid ON public.actor_friendships;
CREATE POLICY actor_friendships_insert_valid
  ON public.actor_friendships
  FOR INSERT
  TO anon, authenticated
  WITH CHECK (
    char_length(trim(coalesce(owner_profile_id, ''))) > 0
    AND char_length(trim(coalesce(friend_profile_id, ''))) > 0
    AND owner_profile_id <> friend_profile_id
  );

DROP POLICY IF EXISTS actor_friendships_update_valid ON public.actor_friendships;
CREATE POLICY actor_friendships_update_valid
  ON public.actor_friendships
  FOR UPDATE
  TO anon, authenticated
  USING (true)
  WITH CHECK (
    char_length(trim(coalesce(owner_profile_id, ''))) > 0
    AND char_length(trim(coalesce(friend_profile_id, ''))) > 0
  );

DROP POLICY IF EXISTS actor_friendships_delete_valid ON public.actor_friendships;
CREATE POLICY actor_friendships_delete_valid
  ON public.actor_friendships
  FOR DELETE
  TO anon, authenticated
  USING (true);

-- RLS for public.lobbies & public.lobby_players (cross-platform multiplayer sync)
ALTER TABLE public.lobbies ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS lobbies_multiplayer_sync_all ON public.lobbies;
CREATE POLICY lobbies_multiplayer_sync_all
  ON public.lobbies
  FOR ALL
  TO anon, authenticated
  USING (true)
  WITH CHECK (true);

ALTER TABLE public.lobby_players ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS lobby_players_multiplayer_sync_all ON public.lobby_players;
CREATE POLICY lobby_players_multiplayer_sync_all
  ON public.lobby_players
  FOR ALL
  TO anon, authenticated
  USING (true)
  WITH CHECK (true);

-- Safe Public Actor Directory Search RPC (strictly exposes ONLY public stage handle,
-- avatar, career rank, and LFG status — NEVER emails, tokens, or credentials)
CREATE OR REPLACE FUNCTION public.search_public_actors(
  p_query text DEFAULT '',
  p_limit integer DEFAULT 25
)
RETURNS TABLE (
  profile_id text,
  stage_handle text,
  avatar_id text,
  career_rank text,
  is_looking_for_match boolean,
  last_online_at timestamptz
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_q text := lower(trim(coalesce(p_query, '')));
  v_lim integer := greatest(1, least(coalesce(p_limit, 25), 50));
BEGIN
  RETURN QUERY
  SELECT
    p.id::text AS profile_id,
    coalesce(nullif(trim(p.stage_handle), ''), p.username, 'StageActor') AS stage_handle,
    coalesce(nullif(trim(p.avatar_id), ''), 'the_method_actor') AS avatar_id,
    coalesce(nullif(trim(p.career_rank), ''), 'STUDIO NEWCOMER') AS career_rank,
    coalesce(p.is_looking_for_match, false) AS is_looking_for_match,
    coalesce(p.last_online_at, p.updated_at, now()) AS last_online_at
  FROM public.profiles p
  WHERE
    v_q = ''
    OR lower(coalesce(p.username, '')) LIKE '%' || v_q || '%'
    OR lower(coalesce(p.stage_handle, '')) LIKE '%' || v_q || '%'
  ORDER BY
    coalesce(p.is_looking_for_match, false) DESC,
    coalesce(p.last_online_at, p.updated_at, now()) DESC
  LIMIT v_lim;
END;
$$;

-- ----------------------------------------------------------------------------
-- STAGE 6 & 7 — EXPLICIT OCT 30, 2026 DATA API GRANTS (ALWAYS LAST)
-- ----------------------------------------------------------------------------
GRANT USAGE ON SCHEMA public TO anon, authenticated;

GRANT SELECT, INSERT, UPDATE, DELETE
  ON TABLE public.player_challenges,
           public.actor_friendships,
           public.lobbies,
           public.lobby_players
  TO anon, authenticated;

REVOKE ALL ON FUNCTION public.search_public_actors(text, integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.search_public_actors(text, integer) TO anon, authenticated;

-- Immediately refresh PostgREST schema cache
NOTIFY pgrst, 'reload schema';
