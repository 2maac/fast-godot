#!/usr/bin/env bash
# Run the deterministic GI parity scene natively (Forward+ / Metal).
#
# Usage:
#   ./run_native.sh [gi_mode] [key=value ...]
#
# Examples:
#   ./run_native.sh sdfgi
#   ./run_native.sh voxelgi
#   ./run_native.sh sdfgi frames=240 sdfgi_bounce_feedback=0
#   ./run_native.sh none quit=0            # leave the window open (no auto-quit)
#
# Environment overrides:
#   GODOT=/path/to/Godot   editor binary (default: the Fast Godot 4.8 app)
#   LOG=path/to/log        log file (default: logs/native_<mode>_<timestamp>.log)
#
# The engine's stdout+stderr is teed into the log; the log always contains the
# [PARITY] lines (init/ready/frame/final/quit) used for the A/B comparison.
#
# NOTE: this runs the full editor binary in "run project" mode, so it needs a
# display (it is NOT --headless). It exits by itself when frames=N is reached
# unless quit=0 is passed.

set -u -o pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GODOT="${GODOT:-$HOME/Applications/Fast_Godot_4.8.app/Contents/MacOS/Godot}"

MODE="${1:-sdfgi}"
if [ "$#" -gt 0 ]; then
  shift
fi

LOG_DIR="$HERE/logs"
mkdir -p "$LOG_DIR"
if [ -z "${LOG:-}" ]; then
  LOG="$LOG_DIR/native_${MODE}_$(date +%Y%m%d-%H%M%S).log"
fi

# Accept both `key=value` and `--key=value`; the scene parser strips `--`.
EXTRA=()
for a in "$@"; do
  case "$a" in
    -*) EXTRA+=("$a") ;;
    *)  EXTRA+=("--$a") ;;
  esac
done

echo "[run_native] godot=$GODOT"
echo "[run_native] project=$HERE mode=$MODE log=$LOG"

"$GODOT" \
  --path "$HERE" \
  --rendering-method forward_plus \
  --rendering-driver metal \
  --resolution 1280x720 \
  --audio-driver Dummy \
  -- --gi="$MODE" --tag=native ${EXTRA[@]+"${EXTRA[@]}"} 2>&1 | tee "$LOG"
