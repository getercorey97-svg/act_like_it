#!/usr/bin/env sh
# Option A Vercel Non-VITE_ Environment Variable Bridge for Flutter Web Builds.
# Passes ONLY the 7 allowlisted client-safe keys; server-only service-role and SFU secrets stay excluded.
set -eu

flutter build web --release \
  --dart-define=SUPABASE_URL="${SUPABASE_URL:-${VITE_SUPABASE_URL:-https://tcflglijmtegujkuzcyn.supabase.co}}" \
  --dart-define=SUPABASE_ANON_KEY="${SUPABASE_ANON_KEY:-${VITE_SUPABASE_ANON_KEY:-sb_publishable_2-0RY7aHtubt70tNha0auQ_QJdi_Bur}}" \
  --dart-define=LIVEKIT_URL="${LIVEKIT_URL:-${VITE_LIVEKIT_URL:-wss://act-like-it-3nsihhbg.livekit.cloud}}" \
  --dart-define=GEMINI_API_KEY="${GEMINI_API_KEY:-${VITE_GEMINI_API_KEY:-}}" \
  --dart-define=GEMINI_API_KEY_BACKUP="${GEMINI_API_KEY_BACKUP:-${VITE_GEMINI_API_KEY_BACKUP:-}}" \
  --dart-define=GROQ_API_KEY="${GROQ_API_KEY:-${VITE_GROQ_API_KEY:-}}" \
  --dart-define=OPENROUTER_API_KEY="${OPENROUTER_API_KEY:-${VITE_OPENROUTER_API_KEY:-}}"
