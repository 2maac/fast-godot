#!/usr/bin/env bash
# Run the deterministic MABA upscaler parity scene natively (Forward+ / Metal).
#
# Usage:
#   ./run_native.sh [key=value ...]
#
# Examples:
#   ./run_native.sh mode=6 scale=0.59 phase=static tag=maba059
#   ./run_native.sh mode=0 scale=1.0 tag=reference     # native-resolution reference
#   ./run_native.sh mode=1 scale=0.59 tag=fsr1
#   ./run_native.sh mode=6 scale=0.59 phase=motion tag=maba059_motion
#
# Environment overrides:
#   GODOT=/path/to/Godot   editor binary (default: the Fast Godot 4.8 app)
#   DRIVER=metal|vulkan    rendering driver (default: metal)
#   LOG=path/to/log        log file (default: logs/native_<tag>_<timestamp>.log)
#
# NOTE: runs the full editor binary in "run project" mode, so it needs a display
# (not --headless).  It exits by itself.

set -u -o pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GODOT="${GODOT:-$HOME/Applications/Fast_Godot_4.8.app/Contents/MacOS/Godot}"
DRIVER="${DRIVER:-metal}"

TAG=""
EXTRA=()
for a in "$@"; do
  case "$a" in
    -*) EXTRA+=("$a") ;;
    *)
      if [[ "$a" == tag=* ]]; then TAG="${a#tag=}"; fi
      EXTRA+=("--$a")
      ;;
  esac
done
[ -n "$TAG" ] || TAG="native"

LOG_DIR="$HERE/logs"
mkdir -p "$LOG_DIR"
if [ -z "${LOG:-}" ]; then
  LOG="$LOG_DIR/native_${TAG}_$(date +%Y%m%d-%H%M%S).log"
fi

echo "[run_native] godot=$GODOT project=$HERE driver=$DRIVER log=$LOG"
"$GODOT" \
  --path "$HERE" \
  --rendering-method forward_plus \
  --rendering-driver "$DRIVER" \
  --resolution 1280x720 \
  --audio-driver Dummy \
  -- ${EXTRA[@]+"${EXTRA[@]}"} 2>&1 | tee "$LOG"
