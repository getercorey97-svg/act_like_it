-- ============================================================================
-- ACT LIKE IT™ — Security Hardening: Server-Side NDA Passcode Vault,
-- Expiring Opaque Session Tokens & pgcrypto HMAC-SHA256 Session Seals
-- Migration: 20261219000001_security_hardening_and_session_seals.sql
--
-- 100% Idempotent · Zero Plaintext Client Passcodes · DENY-ALL RLS Vaults
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- ----------------------------------------------------------------------------
-- 1. Private Server-Side Signing Secret Store (DENY-ALL RLS)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.app_security_secrets (
  secret_name text PRIMARY KEY,
  secret_value text NOT NULL,
  rotated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.app_security_secrets ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.app_security_secrets FROM PUBLIC, anon, authenticated;

DROP POLICY IF EXISTS app_security_secrets_deny_all ON public.app_security_secrets;
CREATE POLICY app_security_secrets_deny_all
  ON public.app_security_secrets
  FOR ALL
  TO anon, authenticated
  USING (false)
  WITH CHECK (false);

INSERT INTO public.app_security_secrets (secret_name, secret_value)
VALUES ('session_seal_hmac_key', encode(gen_random_bytes(32), 'hex'))
ON CONFLICT (secret_name) DO NOTHING;

CREATE OR REPLACE FUNCTION public._get_server_seal_secret()
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_secret text;
BEGIN
  SELECT secret_value
    INTO v_secret
    FROM public.app_security_secrets
   WHERE secret_name = 'session_seal_hmac_key'
   LIMIT 1;

  IF v_secret IS NULL OR char_length(v_secret) < 32 THEN
    v_secret := encode(gen_random_bytes(32), 'hex');
    INSERT INTO public.app_security_secrets (secret_name, secret_value, rotated_at)
    VALUES ('session_seal_hmac_key', v_secret, now())
    ON CONFLICT (secret_name)
    DO UPDATE SET secret_value = EXCLUDED.secret_value, rotated_at = now();
  END IF;

  RETURN v_secret;
END;
$$;

REVOKE ALL ON FUNCTION public._get_server_seal_secret() FROM PUBLIC, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 2. Server-Side NDA Passcode Vault (Hashed Codes Only · DENY-ALL RLS)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.nda_passcode_vault (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  code_hash text UNIQUE NOT NULL,
  label text NOT NULL DEFAULT 'Invite Passcode',
  role text NOT NULL DEFAULT 'tester',
  is_active boolean NOT NULL DEFAULT true,
  max_uses integer NOT NULL DEFAULT 1000,
  use_count integer NOT NULL DEFAULT 0,
  expires_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.nda_passcode_vault ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.nda_passcode_vault FROM PUBLIC, anon, authenticated;

DROP POLICY IF EXISTS nda_passcode_vault_deny_all ON public.nda_passcode_vault;
CREATE POLICY nda_passcode_vault_deny_all
  ON public.nda_passcode_vault
  FOR ALL
  TO anon, authenticated
  USING (false)
  WITH CHECK (false);

-- ----------------------------------------------------------------------------
-- 3. Opaque Expiring NDA & Approved Device Sessions (DENY-ALL RLS)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.nda_signed_sessions (
  token_hash text PRIMARY KEY,
  passcode_hash text NOT NULL,
  device_fingerprint_hash text NOT NULL,
  device_model text NOT NULL DEFAULT '',
  os_version text NOT NULL DEFAULT '',
  role text NOT NULL DEFAULT 'tester',
  nonce text NOT NULL,
  seal_hmac text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz NOT NULL,
  revoked boolean NOT NULL DEFAULT false
);

CREATE INDEX IF NOT EXISTS idx_nda_signed_sessions_expires_at
  ON public.nda_signed_sessions (expires_at);

ALTER TABLE public.nda_signed_sessions ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.nda_signed_sessions FROM PUBLIC, anon, authenticated;

DROP POLICY IF EXISTS nda_signed_sessions_deny_all ON public.nda_signed_sessions;
CREATE POLICY nda_signed_sessions_deny_all
  ON public.nda_signed_sessions
  FOR ALL
  TO anon, authenticated
  USING (false)
  WITH CHECK (false);

-- ----------------------------------------------------------------------------
-- 4. Server-Side HMAC-SHA256 Session Seal Helper (Internal Only)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public._compute_hmac_session_seal(
  p_passcode_hash text,
  p_device_fp_hash text,
  p_nonce text,
  p_expires_epoch bigint,
  p_role text
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_secret text := public._get_server_seal_secret();
  v_payload text;
BEGIN
  v_payload := 'ALI_HMAC_V2|' ||
    coalesce(p_passcode_hash, '') || '|' ||
    coalesce(p_device_fp_hash, '') || '|' ||
    coalesce(p_nonce, '') || '|' ||
    coalesce(p_expires_epoch::text, '0') || '|' ||
    coalesce(p_role, 'tester');
  RETURN 'HMAC256-' || upper(encode(hmac(v_payload::bytea, v_secret::bytea, 'sha256'), 'hex'));
END;
$$;

REVOKE ALL ON FUNCTION public._compute_hmac_session_seal(text, text, text, bigint, text) FROM PUBLIC, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 5. RPC: verify_nda_passcode (Replaces Client-Side Universal Codes & Flags)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.verify_nda_passcode(
  p_passcode text,
  p_device_fingerprint text,
  p_device_model text DEFAULT '',
  p_os_version text DEFAULT ''
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_code text := upper(trim(coalesce(p_passcode, '')));
  v_fp text := trim(coalesce(p_device_fingerprint, ''));
  v_code_hash text;
  v_fp_hash text;
  v_approval record;
  v_vault record;
  v_role text := 'tester';
  v_raw_token text;
  v_token_hash text;
  v_nonce text;
  v_expires_at timestamptz := now() + interval '24 hours';
  v_expires_epoch bigint;
  v_seal text;
BEGIN
  IF char_length(v_code) < 4 OR char_length(v_fp) < 4 THEN
    RETURN jsonb_build_object('ok', false, 'status', 'invalid_input', 'error', 'Passcode and device fingerprint are required.');
  END IF;

  v_code_hash := encode(digest(v_code, 'sha256'), 'hex');
  v_fp_hash := encode(digest(v_fp, 'sha256'), 'hex');

  -- A) Check individual NDA tester dossier table first
  IF to_regclass('public.nda_tester_approvals') IS NOT NULL THEN
    SELECT *
      INTO v_approval
      FROM public.nda_tester_approvals
     WHERE upper(trim(coalesce(unique_passcode, ''))) = v_code
     LIMIT 1;

    IF FOUND THEN
      IF coalesce(v_approval.approval_status, 'pending') = 'pending' THEN
        RETURN jsonb_build_object('ok', false, 'status', 'pending_approval', 'error', 'NDA dossier is pending Founder approval.');
      ELSIF coalesce(v_approval.approval_status, 'pending') = 'rejected' THEN
        RETURN jsonb_build_object('ok', false, 'status', 'rejected', 'error', 'Access request was declined by Studio Administration.');
      ELSIF coalesce(v_approval.bound_device_fingerprint, '') <> ''
            AND v_approval.bound_device_fingerprint <> v_fp THEN
        RETURN jsonb_build_object('ok', false, 'status', 'breach_detected', 'error', 'Passcode is bound to a different authorized device.');
      END IF;
      v_role := 'approved_tester';
    END IF;
  END IF;

  -- B) Check server-side hashed invite vault (no plaintext codes in client bundles)
  IF v_role = 'tester' THEN
    SELECT *
      INTO v_vault
      FROM public.nda_passcode_vault
     WHERE code_hash = v_code_hash
       AND is_active = true
       AND (expires_at IS NULL OR expires_at > now())
       AND use_count < max_uses
     LIMIT 1;

    IF NOT FOUND THEN
      RETURN jsonb_build_object('ok', false, 'status', 'unrecognized', 'error', 'Unrecognized or expired studio passcode.');
    END IF;

    UPDATE public.nda_passcode_vault
       SET use_count = use_count + 1
     WHERE id = v_vault.id;

    v_role := coalesce(v_vault.role, 'beta_tester');
  END IF;

  -- Opportunistic cleanup of expired sessions
  DELETE FROM public.nda_signed_sessions
   WHERE expires_at < now() - interval '7 days';

  v_raw_token := encode(gen_random_bytes(32), 'hex');
  v_token_hash := encode(digest(v_raw_token, 'sha256'), 'hex');
  v_nonce := encode(gen_random_bytes(16), 'hex');
  v_expires_epoch := floor(extract(epoch FROM v_expires_at))::bigint;
  v_seal := public._compute_hmac_session_seal(v_code_hash, v_fp_hash, v_nonce, v_expires_epoch, v_role);

  INSERT INTO public.nda_signed_sessions (
    token_hash,
    passcode_hash,
    device_fingerprint_hash,
    device_model,
    os_version,
    role,
    nonce,
    seal_hmac,
    expires_at,
    revoked
  ) VALUES (
    v_token_hash,
    v_code_hash,
    v_fp_hash,
    left(trim(coalesce(p_device_model, '')), 120),
    left(trim(coalesce(p_os_version, '')), 64),
    v_role,
    v_nonce,
    v_seal,
    v_expires_at,
    false
  );

  RETURN jsonb_build_object(
    'ok', true,
    'status', 'unlocked_tester',
    'role', v_role,
    'session_token', v_raw_token,
    'session_seal', v_seal,
    'nonce', v_nonce,
    'expires_at', v_expires_at
  );
END;
$$;

REVOKE ALL ON FUNCTION public.verify_nda_passcode(text, text, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.verify_nda_passcode(text, text, text, text) TO anon, authenticated;

-- ----------------------------------------------------------------------------
-- 6. RPC: register_approved_device (Server-Validated Device Binding)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.register_approved_device(
  p_session_token text,
  p_device_fingerprint text,
  p_device_model text DEFAULT '',
  p_os_version text DEFAULT ''
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_raw text := trim(coalesce(p_session_token, ''));
  v_fp text := trim(coalesce(p_device_fingerprint, ''));
  v_token_hash text;
  v_fp_hash text;
  v_session public.nda_signed_sessions%ROWTYPE;
  v_new_nonce text;
  v_expires_epoch bigint;
  v_new_seal text;
BEGIN
  IF char_length(v_raw) < 32 OR char_length(v_fp) < 4 THEN
    RETURN jsonb_build_object('ok', false, 'error', 'INVALID_SESSION_OR_DEVICE');
  END IF;

  v_token_hash := encode(digest(v_raw, 'sha256'), 'hex');
  SELECT *
    INTO v_session
    FROM public.nda_signed_sessions
   WHERE token_hash = v_token_hash
     AND revoked = false
     AND expires_at > now()
   LIMIT 1;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'error', 'UNAUTHORIZED_SESSION');
  END IF;

  v_fp_hash := encode(digest(v_fp, 'sha256'), 'hex');
  v_new_nonce := encode(gen_random_bytes(16), 'hex');
  v_expires_epoch := floor(extract(epoch FROM v_session.expires_at))::bigint;
  v_new_seal := public._compute_hmac_session_seal(
    v_session.passcode_hash,
    v_fp_hash,
    v_new_nonce,
    v_expires_epoch,
    v_session.role
  );

  UPDATE public.nda_signed_sessions
     SET device_fingerprint_hash = v_fp_hash,
         device_model = left(trim(coalesce(p_device_model, device_model)), 120),
         os_version = left(trim(coalesce(p_os_version, os_version)), 64),
         nonce = v_new_nonce,
         seal_hmac = v_new_seal
   WHERE token_hash = v_token_hash;

  RETURN jsonb_build_object(
    'ok', true,
    'session_seal', v_new_seal,
    'nonce', v_new_nonce,
    'expires_at', v_session.expires_at
  );
END;
$$;

REVOKE ALL ON FUNCTION public.register_approved_device(text, text, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.register_approved_device(text, text, text, text) TO anon, authenticated;

-- ----------------------------------------------------------------------------
-- 7. RPC: verify_nda_session_token (Verifies Opaque Token & HMAC Seal)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.verify_nda_session_token(
  p_session_token text,
  p_device_fingerprint text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_raw text := trim(coalesce(p_session_token, ''));
  v_fp text := trim(coalesce(p_device_fingerprint, ''));
  v_token_hash text;
  v_fp_hash text;
  v_session public.nda_signed_sessions%ROWTYPE;
  v_expected_seal text;
BEGIN
  IF char_length(v_raw) < 32 OR char_length(v_fp) < 4 THEN
    RETURN jsonb_build_object('ok', false, 'valid', false);
  END IF;

  v_token_hash := encode(digest(v_raw, 'sha256'), 'hex');
  v_fp_hash := encode(digest(v_fp, 'sha256'), 'hex');

  SELECT *
    INTO v_session
    FROM public.nda_signed_sessions
   WHERE token_hash = v_token_hash
     AND revoked = false
     AND expires_at > now()
   LIMIT 1;

  IF NOT FOUND OR v_session.device_fingerprint_hash <> v_fp_hash THEN
    RETURN jsonb_build_object('ok', false, 'valid', false);
  END IF;

  v_expected_seal := public._compute_hmac_session_seal(
    v_session.passcode_hash,
    v_fp_hash,
    v_session.nonce,
    floor(extract(epoch FROM v_session.expires_at))::bigint,
    v_session.role
  );

  IF v_session.seal_hmac <> v_expected_seal THEN
    RETURN jsonb_build_object('ok', false, 'valid', false);
  END IF;

  RETURN jsonb_build_object(
    'ok', true,
    'valid', true,
    'role', v_session.role,
    'expires_at', v_session.expires_at
  );
END;
$$;

REVOKE ALL ON FUNCTION public.verify_nda_session_token(text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.verify_nda_session_token(text, text) TO anon, authenticated;

-- ----------------------------------------------------------------------------
-- 8. Refresh PostgREST Schema Cache
-- ----------------------------------------------------------------------------
GRANT USAGE ON SCHEMA public TO anon, authenticated;
NOTIFY pgrst, 'reload schema';
