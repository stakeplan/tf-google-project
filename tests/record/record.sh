#!/usr/bin/env bash
set -euo pipefail

if [[ -z "${PROJECT_ID:-}" || -z "${RECORD_PATH:-}" ]]; then
  echo "PROJECT_ID and RECORD_PATH are required." >&2
  exit 1
fi

mkdir -p "$(dirname "$RECORD_PATH")"
printf '%s\n' "$PROJECT_ID" >"$RECORD_PATH"
