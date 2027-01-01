#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: ./fix-bottle.sh <BOTTLE_NAME> [--no-dxmt]

Fixes "At Fate's End Demo" boot-screen freeze in a CrossOver bottle on macOS:
  1. Pre-creates missing 0-byte placeholder .sav files to work around Unity 6 Mono's
     GetLastWin32Error() IOException on Wine/CrossOver.
  2. Configures the bottle's graphics backend to DXMT in cxbottle.conf (unless --no-dxmt is passed).

Options:
  --no-dxmt   Skip updating CX_GRAPHICS_BACKEND in cxbottle.conf.
  -h, --help  Show this help message.
EOF
}

if [[ $# -lt 1 || "$1" == "-h" || "$1" == "--help" ]]; then
  usage
  exit 0
fi

BOTTLE_NAME="$1"
shift

SET_DXMT=1
while [[ $# -gt 0 ]]; do
  case "$1" in
    --no-dxmt)
      SET_DXMT=0
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

BOTTLE_ROOT="$(defaults read com.codeweavers.CrossOver BottleDir 2>/dev/null || echo "$HOME/Library/Application Support/CrossOver/Bottles")"
BOTTLE_DIR="$BOTTLE_ROOT/$BOTTLE_NAME"

if [[ ! -d "$BOTTLE_DIR" ]]; then
  echo "Error: CrossOver bottle not found at: $BOTTLE_DIR" >&2
  exit 1
fi

SAVE_DIR="$BOTTLE_DIR/drive_c/users/crossover/AppData/LocalLow/Thunder Lotus/At Fate's End"
mkdir -p "$SAVE_DIR"

PLACEHOLDERS=(
  "SAVE_OPTIONS.sav"
  "SAVE_OPTIONS_BACKUP.sav"
  "USER_INFO.sav"
  "USER_INFO_BACKUP.sav"
  "SF_SAVE_GAME0.sav"
  "SF_SAVE_GAME0_BACKUP.sav"
  "SF_SAVE_GAME_BACKUP0.sav"
)

echo "Target bottle: $BOTTLE_DIR"
echo "Ensuring placeholder save files exist in: $SAVE_DIR"
for f in "${PLACEHOLDERS[@]}"; do
  if [[ -f "$SAVE_DIR/$f" ]]; then
    echo "  [keep]   $f (already exists)"
  else
    touch "$SAVE_DIR/$f"
    echo "  [create] $f"
  fi
done

if [[ "$SET_DXMT" -eq 1 ]]; then
  CONF="$BOTTLE_DIR/cxbottle.conf"
  if [[ ! -f "$CONF" ]]; then
    echo "Warning: cxbottle.conf not found at $CONF; skipping DXMT configuration." >&2
  else
    python3 - "$CONF" <<'PY'
import re, sys
path = sys.argv[1]
with open(path, "r", encoding="utf-8") as f:
    text = f.read()

if re.search(r'^"CX_GRAPHICS_BACKEND"\s*=', text, flags=re.M):
    new_text = re.sub(
        r'^"CX_GRAPHICS_BACKEND"\s*=.*$',
        '"CX_GRAPHICS_BACKEND" = "dxmt"',
        text,
        flags=re.M,
    )
elif "[EnvironmentVariables]" in text:
    new_text = text.replace(
        "[EnvironmentVariables]",
        '[EnvironmentVariables]\n"CX_GRAPHICS_BACKEND" = "dxmt"',
        1,
    )
else:
    new_text = text.rstrip() + '\n\n[EnvironmentVariables]\n"CX_GRAPHICS_BACKEND" = "dxmt"\n'

if new_text != text:
    with open(path, "w", encoding="utf-8") as f:
        f.write(new_text)
    print('Updated cxbottle.conf: "CX_GRAPHICS_BACKEND" = "dxmt"')
else:
    print('cxbottle.conf already has "CX_GRAPHICS_BACKEND" = "dxmt"')
PY
  fi
fi

echo ""
echo "Done! If Steam is currently running in '$BOTTLE_NAME', restart Steam (or the bottle) so DXMT takes effect."
