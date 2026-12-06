#!/usr/bin/env bash
# Render docs/previews/launcher.html at 2752x2064. Linux-only helper.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
HTML="$ROOT/docs/previews/launcher.html"
OUT="$ROOT/docs/previews/screenshots"
mkdir -p "$OUT"
CHROME=""
for c in google-chrome chromium chromium-browser google-chrome-stable; do
  if command -v "$c" >/dev/null 2>&1; then
    CHROME="$c"
    break
  fi
done
if [[ -z "$CHROME" ]]; then
  echo "No Chrome/Chromium on PATH" >&2
  exit 1
fi
SCREENS=(library detail downloads signin guard qr account diagnostics sessions import gpu settings mods controller)
FILE_URL="file://${HTML}"
for screen in "${SCREENS[@]}"; do
  dest="$OUT/${screen}.png"
  echo "capture $screen"
  timeout 25 "$CHROME" \
    --headless=new \
    --no-sandbox \
    --disable-dbus \
    --disable-gpu \
    --hide-scrollbars \
    --force-device-scale-factor=1 \
    --window-size=2752,2064 \
    --virtual-time-budget=5000 \
    --screenshot="$dest" \
    "${FILE_URL}#${screen}" \
    >/dev/null 2>&1 || true
  if [[ -n "${CINDERFORGE_ARTIFACT_DIR:-}" && -f "$dest" ]]; then
    mkdir -p "$CINDERFORGE_ARTIFACT_DIR"
    cp "$dest" "$CINDERFORGE_ARTIFACT_DIR/${screen}.png"
  fi
done
ls -la "$OUT"
