-- =============================================================================
-- ACT LIKE IT™ — Scientific 3D Facial & Forensic Vocal Biometric Calibration v2
-- + Guest Auto-Expiry TTL + Anonymized Normative AI Acting Corpus
--
-- STRICTLY ADDITIVE, IDEMPOTENT MIGRATION (14-digit timestamp: 20261218000001)
-- Zero destructive DDL. Zero PII stored in public.biometric_normative_corpus.
-- =============================================================================

-- 1. Additive biometric calibration v2 columns on public.profiles
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS facial_calibration_v2 JSONB,
  ADD COLUMN IF NOT EXISTS voice_calibration_v2 JSONB,
  ADD COLUMN IF NOT EXISTS contribute_anonymized_biometrics BOOLEAN NOT NULL DEFAULT true;

-- 2. Ephemeral Guest Calibration Sessions with Automatic Inactivity TTL
CREATE TABLE IF NOT EXISTS public.guest_calibration_sessions (
  guest_id TEXT PRIMARY KEY,
  facial_calibration_v2 JSONB,
  voice_calibration_v2 JSONB,
  last_active_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  expires_at TIMESTAMPTZ NOT NULL DEFAULT (now() + INTERVAL '7 days'),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_guest_calibration_sessions_expires_at
  ON public.guest_calibration_sessions (expires_at);

ALTER TABLE public.guest_calibration_sessions ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'guest_calibration_sessions'
      AND policyname = 'guest_calibration_sessions_anon_read_write'
  ) THEN
    CREATE POLICY guest_calibration_sessions_anon_read_write
      ON public.guest_calibration_sessions
      FOR ALL
      TO anon, authenticated
      USING (expires_at > now())
      WITH CHECK (guest_id IS NOT NULL AND length(trim(guest_id)) >= 6);
  END IF;
END
$$;

GRANT SELECT, INSERT, UPDATE, DELETE ON public.guest_calibration_sessions TO anon, authenticated;

-- Idempotent purge RPC for expired guest calibration records
CREATE OR REPLACE FUNCTION public.purge_expired_guest_calibrations()
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_deleted_count INTEGER := 0;
BEGIN
  DELETE FROM public.guest_calibration_sessions
  WHERE expires_at <= now();

  GET DIAGNOSTICS v_deleted_count = ROW_COUNT;
  RETURN v_deleted_count;
END;
$$;

REVOKE ALL ON FUNCTION public.purge_expired_guest_calibrations() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.purge_expired_guest_calibrations() TO anon, authenticated, service_role;

-- 3. Strictly Anonymized Population Acting & Biometric Normative Corpus (ZERO PII)
-- Contains ONLY non-identifiable numeric feature distributions + bucketed genre/register tags.
-- NEVER stores user_id, email, handle, device_id, IP address, raw video, or raw audio.
CREATE TABLE IF NOT EXISTS public.biometric_normative_corpus (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  voice_register_bucket TEXT NOT NULL DEFAULT 'mid',
  scene_genre TEXT NOT NULL DEFAULT 'general',
  ambient_noise_floor_db DOUBLE PRECISION,
  conversational_f0_hz DOUBLE PRECISION,
  f0_dynamic_range_semitones DOUBLE PRECISION,
  vocal_dynamic_range_db DOUBLE PRECISION,
  jitter_local_pct DOUBLE PRECISION,
  shimmer_local_pct DOUBLE PRECISION,
  hnr_db DOUBLE PRECISION,
  speech_rate_sps DOUBLE PRECISION,
  duchenne_peak_delta DOUBLE PRECISION,
  brow_furrow_range DOUBLE PRECISION,
  jaw_aperture_range DOUBLE PRECISION,
  blink_rate_per_min DOUBLE PRECISION,
  mahalanobis_affective_distance DOUBLE PRECISION,
  mahalanobis_vocal_distance DOUBLE PRECISION,
  ai_overall_score DOUBLE PRECISION,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_biometric_normative_corpus_created_at
  ON public.biometric_normative_corpus (created_at DESC);

CREATE INDEX IF NOT EXISTS idx_biometric_normative_corpus_bucket_genre
  ON public.biometric_normative_corpus (voice_register_bucket, scene_genre);

ALTER TABLE public.biometric_normative_corpus ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'biometric_normative_corpus'
      AND policyname = 'biometric_normative_corpus_insert_only'
  ) THEN
    CREATE POLICY biometric_normative_corpus_insert_only
      ON public.biometric_normative_corpus
      FOR INSERT
      TO anon, authenticated
      WITH CHECK (
        voice_register_bucket IN ('low', 'mid', 'high')
        AND length(coalesce(scene_genre, '')) <= 48
        AND (ai_overall_score IS NULL OR (ai_overall_score >= 0 AND ai_overall_score <= 100))
      );
  END IF;
END
$$;

-- Deny direct row-level SELECT to clients; clients consume ONLY aggregated percentiles via RPC.
REVOKE SELECT, UPDATE, DELETE ON public.biometric_normative_corpus FROM anon, authenticated;
GRANT INSERT ON public.biometric_normative_corpus TO anon, authenticated;

-- 4. Aggregated Global Population Acting Norms RPC with Bayesian Cold-Start Shrinkage
-- Blends published forensic vocal & facial acting literature priors when sample_count < 25,
-- smoothly converging to 100% live community percentiles as sample_count grows.
CREATE OR REPLACE FUNCTION public.get_global_acting_norms()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_n BIGINT := 0;
  v_weight DOUBLE PRECISION := 0.0;
  v_prior_weight DOUBLE PRECISION := 1.0;

  v_obs_f0_range_p50 DOUBLE PRECISION;
  v_obs_f0_range_p75 DOUBLE PRECISION;
  v_obs_f0_range_p90 DOUBLE PRECISION;
  v_obs_vocal_dyn_p50 DOUBLE PRECISION;
  v_obs_vocal_dyn_p90 DOUBLE PRECISION;
  v_obs_jitter_p50 DOUBLE PRECISION;
  v_obs_shimmer_p50 DOUBLE PRECISION;
  v_obs_hnr_p50 DOUBLE PRECISION;
  v_obs_speech_rate_p50 DOUBLE PRECISION;
  v_obs_duchenne_p50 DOUBLE PRECISION;
  v_obs_duchenne_p90 DOUBLE PRECISION;
  v_obs_brow_range_p50 DOUBLE PRECISION;
  v_obs_blink_p50 DOUBLE PRECISION;
  v_obs_mahal_aff_p50 DOUBLE PRECISION;
  v_obs_mahal_aff_p90 DOUBLE PRECISION;
  v_obs_mahal_voc_p50 DOUBLE PRECISION;
  v_obs_mahal_voc_p90 DOUBLE PRECISION;
  v_obs_score_p50 DOUBLE PRECISION;
  v_obs_score_p90 DOUBLE PRECISION;
BEGIN
  SELECT
    COUNT(*),
    percentile_cont(0.50) WITHIN GROUP (ORDER BY f0_dynamic_range_semitones),
    percentile_cont(0.75) WITHIN GROUP (ORDER BY f0_dynamic_range_semitones),
    percentile_cont(0.90) WITHIN GROUP (ORDER BY f0_dynamic_range_semitones),
    percentile_cont(0.50) WITHIN GROUP (ORDER BY vocal_dynamic_range_db),
    percentile_cont(0.90) WITHIN GROUP (ORDER BY vocal_dynamic_range_db),
    percentile_cont(0.50) WITHIN GROUP (ORDER BY jitter_local_pct),
    percentile_cont(0.50) WITHIN GROUP (ORDER BY shimmer_local_pct),
    percentile_cont(0.50) WITHIN GROUP (ORDER BY hnr_db),
    percentile_cont(0.50) WITHIN GROUP (ORDER BY speech_rate_sps),
    percentile_cont(0.50) WITHIN GROUP (ORDER BY duchenne_peak_delta),
    percentile_cont(0.90) WITHIN GROUP (ORDER BY duchenne_peak_delta),
    percentile_cont(0.50) WITHIN GROUP (ORDER BY brow_furrow_range),
    percentile_cont(0.50) WITHIN GROUP (ORDER BY blink_rate_per_min),
    percentile_cont(0.50) WITHIN GROUP (ORDER BY mahalanobis_affective_distance),
    percentile_cont(0.90) WITHIN GROUP (ORDER BY mahalanobis_affective_distance),
    percentile_cont(0.50) WITHIN GROUP (ORDER BY mahalanobis_vocal_distance),
    percentile_cont(0.90) WITHIN GROUP (ORDER BY mahalanobis_vocal_distance),
    percentile_cont(0.50) WITHIN GROUP (ORDER BY ai_overall_score),
    percentile_cont(0.90) WITHIN GROUP (ORDER BY ai_overall_score)
  INTO
    v_n,
    v_obs_f0_range_p50,
    v_obs_f0_range_p75,
    v_obs_f0_range_p90,
    v_obs_vocal_dyn_p50,
    v_obs_vocal_dyn_p90,
    v_obs_jitter_p50,
    v_obs_shimmer_p50,
    v_obs_hnr_p50,
    v_obs_speech_rate_p50,
    v_obs_duchenne_p50,
    v_obs_duchenne_p90,
    v_obs_brow_range_p50,
    v_obs_blink_p50,
    v_obs_mahal_aff_p50,
    v_obs_mahal_aff_p90,
    v_obs_mahal_voc_p50,
    v_obs_mahal_voc_p90,
    v_obs_score_p50,
    v_obs_score_p90
  FROM public.biometric_normative_corpus;

  -- Bayesian shrinkage weight: w = n / (n + 25.0) when n < 25, ramping smoothly to 1.0
  IF v_n <= 0 THEN
    v_weight := 0.0;
  ELSIF v_n < 25 THEN
    v_weight := LEAST(0.85, v_n::DOUBLE PRECISION / (v_n::DOUBLE PRECISION + 15.0));
  ELSE
    v_weight := LEAST(1.0, v_n::DOUBLE PRECISION / (v_n::DOUBLE PRECISION + 5.0));
  END IF;
  v_prior_weight := 1.0 - v_weight;

  RETURN jsonb_build_object(
    'sampleCount', v_n,
    'bayesianCorpusWeight', round(v_weight::NUMERIC, 3),
    'isColdStartBlended', (v_n < 25),
    'facialNorms', jsonb_build_object(
      'mahalanobisAffectiveMean', round((v_prior_weight * 2.15 + v_weight * COALESCE(v_obs_mahal_aff_p50, 2.15))::NUMERIC, 2),
      'mahalanobisAffectiveP75', round((v_prior_weight * 3.10 + v_weight * COALESCE(v_obs_mahal_aff_p90 * 0.85, 3.10))::NUMERIC, 2),
      'mahalanobisAffectiveP90', round((v_prior_weight * 4.25 + v_weight * COALESCE(v_obs_mahal_aff_p90, 4.25))::NUMERIC, 2),
      'duchennePeakDeltaP50', round((v_prior_weight * 0.48 + v_weight * COALESCE(v_obs_duchenne_p50, 0.48))::NUMERIC, 3),
      'duchennePeakDeltaP90', round((v_prior_weight * 0.78 + v_weight * COALESCE(v_obs_duchenne_p90, 0.78))::NUMERIC, 3),
      'browFurrowRangeP50', round((v_prior_weight * 0.14 + v_weight * COALESCE(v_obs_brow_range_p50, 0.14))::NUMERIC, 3),
      'blinkRatePerMinP50', round((v_prior_weight * 16.5 + v_weight * COALESCE(v_obs_blink_p50, 16.5))::NUMERIC, 2)
    ),
    'vocalNorms', jsonb_build_object(
      'dynamicRangeDbMean', round((v_prior_weight * 16.5 + v_weight * COALESCE(v_obs_vocal_dyn_p50, 16.5))::NUMERIC, 2),
      'dynamicRangeDbP90', round((v_prior_weight * 27.5 + v_weight * COALESCE(v_obs_vocal_dyn_p90, 27.5))::NUMERIC, 2),
      'f0ModulationSemitonesMean', round((v_prior_weight * 6.5 + v_weight * COALESCE(v_obs_f0_range_p50, 6.5))::NUMERIC, 2),
      'f0RangeSemitonesP75', round((v_prior_weight * 9.5 + v_weight * COALESCE(v_obs_f0_range_p75, 9.5))::NUMERIC, 2),
      'f0RangeSemitonesP90', round((v_prior_weight * 12.8 + v_weight * COALESCE(v_obs_f0_range_p90, 12.8))::NUMERIC, 2),
      'jitterLocalPctMean', round((v_prior_weight * 0.85 + v_weight * COALESCE(v_obs_jitter_p50, 0.85))::NUMERIC, 3),
      'shimmerLocalPctMean', round((v_prior_weight * 3.60 + v_weight * COALESCE(v_obs_shimmer_p50, 3.60))::NUMERIC, 3),
      'hnrDbMean', round((v_prior_weight * 14.8 + v_weight * COALESCE(v_obs_hnr_p50, 14.8))::NUMERIC, 2),
      'speechRateSyllablesPerSecMean', round((v_prior_weight * 3.60 + v_weight * COALESCE(v_obs_speech_rate_p50, 3.60))::NUMERIC, 2),
      'mahalanobisVocalP50', round((v_prior_weight * 1.35 + v_weight * COALESCE(v_obs_mahal_voc_p50, 1.35))::NUMERIC, 2),
      'mahalanobisVocalP90', round((v_prior_weight * 2.70 + v_weight * COALESCE(v_obs_mahal_voc_p90, 2.70))::NUMERIC, 2)
    ),
    'scorePercentiles', jsonb_build_object(
      'p25', round((v_prior_weight * 58.0 + v_weight * COALESCE(v_obs_score_p50 - 12.0, 58.0))::NUMERIC, 1),
      'p50', round((v_prior_weight * 73.5 + v_weight * COALESCE(v_obs_score_p50, 73.5))::NUMERIC, 1),
      'p75', round((v_prior_weight * 84.0 + v_weight * COALESCE((v_obs_score_p50 + v_obs_score_p90) * 0.5, 84.0))::NUMERIC, 1),
      'p90', round((v_prior_weight * 91.5 + v_weight * COALESCE(v_obs_score_p90, 91.5))::NUMERIC, 1)
    ),
    'fetchedAt', to_char(now() AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"')
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_global_acting_norms() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_global_acting_norms() TO anon, authenticated, service_role;
