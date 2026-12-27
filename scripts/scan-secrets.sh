#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/.local/share/mise/shims:$HOME/.local/bin:$PATH"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG_FILE="${ROOT_DIR}/.betterleaks.toml"

log() { printf "\n==> %s\n" "$*"; }

if ! command -v betterleaks >/dev/null 2>&1; then
  echo "ERROR: betterleaks not found. Run 'make bootstrap' or 'mise install' first." >&2
  exit 1
fi

log "Validating Betterleaks configuration (.betterleaks.toml)"
betterleaks config check "${CONFIG_FILE}"

log "Scanning working tree for leaked passwords and secrets"
betterleaks fs --no-banner --redact --config "${CONFIG_FILE}" "${ROOT_DIR}"

if git -C "${ROOT_DIR}" rev-parse --verify HEAD >/dev/null 2>&1; then
  log "Scanning Git history for leaked secrets"
  betterleaks git --no-banner --redact --config "${CONFIG_FILE}" "${ROOT_DIR}"
fi

log "Running Betterleaks negative self-test (verifying leaked password detection)"
SELF_TEST_FILE="$(mktemp)"
trap 'rm -f "$SELF_TEST_FILE"' EXIT
KEY_NAME="db_pass""word"
FAKE_VAL="SyntheticLeakTest99!"
printf '%s = "%s"\n' "$KEY_NAME" "$FAKE_VAL" > "$SELF_TEST_FILE"
if betterleaks fs --no-banner --redact --silent --config "${CONFIG_FILE}" "$SELF_TEST_FILE"; then
  echo "ERROR: Betterleaks self-test failed — expected hardcoded password to be caught!" >&2
  exit 1
else
  echo "  [OK] Betterleaks successfully caught and blocked dummy hardcoded password."
fi

log "Betterleaks secret & password scan PASSED!"
