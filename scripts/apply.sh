#!/usr/bin/env bash
# Applies LiveContainer Plus to ./lc with the options of the workflow form. Used by both jobs of build.yml.
#   INPUT_APP_NAME, INPUT_BUNDLE_ID, STRICT, F_WINDOWS, F_MULTI, F_AUDIO, F_APPEARANCE
# Writes report.md, and APP_NAME, APP_SLUG and BUNDLE_ID to $GITHUB_ENV.
set -euo pipefail

APP_NAME="${INPUT_APP_NAME:-LiveContainer Plus}"
BUNDLE_ID="${INPUT_BUNDLE_ID:-com.kdt.livecontainer.plus}"
echo "$APP_NAME" | grep -Eq '^[A-Za-z0-9 +._-]{1,30}$' || { echo "::error::app_name may contain letters, digits, spaces and + . _ - (max 30)"; exit 1; }
echo "$BUNDLE_ID" | grep -Eq '^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$' || { echo "::error::bundle_id must look like com.example.name"; exit 1; }

features=""
add() { if [ "$2" != "false" ]; then features="${features:+$features,}$1"; fi; }
add windows "${F_WINDOWS:-true}"
add multi_instance "${F_MULTI:-true}"
add audio "${F_AUDIO:-true}"
add appearance "${F_APPEARANCE:-true}"

args=()
if [ "${STRICT:-false}" = "true" ]; then args+=(--strict); fi
python3 patcher/apply.py --lc lc --features "$features" --app-name "$APP_NAME" --bundle-id "$BUNDLE_ID" --report report.md ${args[@]+"${args[@]}"}

{
  echo "APP_NAME=$APP_NAME"
  echo "APP_SLUG=$(echo "$APP_NAME" | tr -cd 'A-Za-z0-9')"
  echo "BUNDLE_ID=$BUNDLE_ID"
} >> "${GITHUB_ENV:-/dev/null}"
