#!/bin/bash
# Smoke test of the package in <packages dir>: extracted (Linux), installed
# silently (Windows) or copied from the disk image (macOS), then run with a
# clean home folder and smoke_test.py.
#
#   smoke-test.sh <packages dir> <work dir>
set -euo pipefail
PACKAGES=$(cd "$1" && pwd)
WORK=$(mkdir -p "$2" && cd "$2" && pwd)
SCRIPT="$(cd "$(dirname "$0")" && pwd)/smoke_test.py"
export HOME="$WORK/home" USERPROFILE="$WORK/home" APPDATA="$WORK/home/AppData/Roaming" LOCALAPPDATA="$WORK/home/AppData/Local"
mkdir -p "$HOME" "$APPDATA" "$LOCALAPPDATA"

case "$(uname -s)" in
  Linux*)
    tar -xzf "$PACKAGES"/SlicerAstro-*.tar.gz -C "$WORK"
    APP=$(find "$WORK" -maxdepth 2 -type f -name SlicerAstro -perm -u+x | head -1)
    RUN=()
    if [ -z "${DISPLAY:-}" ]; then RUN=(xvfb-run -a -s "-screen 0 1600x1000x24"); fi
    export QT_QPA_PLATFORM=xcb
    ;;
  MINGW*|MSYS*|CYGWIN*)
    INSTALLER=$(ls "$PACKAGES"/SlicerAstro-*.exe | head -1)
    "$INSTALLER" /S /D="$(cygpath -w "$WORK/install")"
    APP=$(find "$WORK/install" -maxdepth 1 -name SlicerAstro.exe | head -1)
    RUN=()
    ;;
  Darwin*)
    MOUNT="$WORK/mount"
    mkdir -p "$MOUNT"
    hdiutil attach -nobrowse -readonly -mountpoint "$MOUNT" "$PACKAGES"/SlicerAstro-*.dmg
    cp -R "$MOUNT"/*.app "$WORK/"
    hdiutil detach "$MOUNT"
    APP=$(find "$WORK" -maxdepth 4 -path '*.app/Contents/MacOS/SlicerAstro' | head -1)
    RUN=()
    ;;
esac
echo "== Smoke test of $APP"
${RUN[@]+"${RUN[@]}"} "$APP" --no-splash --testing --python-script "$SCRIPT" 2>&1 | tee "$WORK/smoke.log"
status=${PIPESTATUS[0]}
grep -q '^SMOKE PASSED' "$WORK/smoke.log" && [ "$status" -eq 0 ]
