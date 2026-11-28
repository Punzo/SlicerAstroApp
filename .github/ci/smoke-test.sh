#!/bin/bash
# Smoke test of the package in <packages dir>: extracted (Linux), installed
# silently (Windows) or copied from the disk image (macOS), then run with a
# clean home folder and smoke_test.py.
#
#   smoke-test.sh <packages dir> <work dir>
set -euo pipefail
PACKAGES=$(cd "$1" && pwd)
WORK=$(mkdir -p "$2" && cd "$2" && pwd)
CI_DIR="$(cd "$(dirname "$0")" && pwd)"
SCRIPT="$CI_DIR/smoke_test.py"
REAL_HOME=$HOME
# time limits (GNU timeout; Homebrew coreutils on macOS: gtimeout)
TIMEOUT=$(command -v gtimeout || command -v timeout || true)
limit() { if [ -n "$TIMEOUT" ]; then "$TIMEOUT" --signal=KILL "$@"; else shift; "$@"; fi; }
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
    # no conversion of the /S and /D= arguments to paths by the bash of Git
    MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*' limit 600 "$INSTALLER" /S /D="$(cygpath -w "$WORK/install")"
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
touch "$WORK/started"
set +e
limit 900 ${RUN[@]+"${RUN[@]}"} "$APP" --no-splash --testing --python-script "$SCRIPT" 2>&1 | tee "$WORK/smoke.log"
status=${PIPESTATUS[0]}
set -e
if grep -q '^SMOKE PASSED' "$WORK/smoke.log" && [ "$status" -eq 0 ]; then
  exit 0
fi

# diagnostics of the failure
echo "== Smoke test failed (exit code $status)"
case "$(uname -s)" in
  Darwin*)
    BUNDLE=${APP%/Contents/MacOS/*}
    echo "== code signature"
    codesign --verify --deep --strict "$BUNDLE" 2>&1 | tail -20 || true
    file "$BUNDLE"/Contents/MacOS/* "$BUNDLE"/Contents/bin/* 2>/dev/null || true
    # the launcher (CTKAppLauncher) is an x86_64 program: Rosetta 2 on arm64
    if /usr/bin/arch -x86_64 /usr/bin/true 2>/dev/null; then echo "Rosetta 2: available"; else echo "Rosetta 2: not available"; fi
    # the crash reports are written a few seconds after the crash
    for _ in 1 2 3 4 5 6; do
      reports=$(find "$REAL_HOME/Library/Logs/DiagnosticReports" -newer "$WORK/started" -type f 2>/dev/null || true)
      [ -n "$reports" ] && break
      sleep 5
    done
    for report in $reports; do
      echo "== crash report $report"
      python3 "$CI_DIR/crash_report.py" "$report" || head -c 6000 "$report"
    done
    ;;
esac
find "$HOME" "${TMPDIR:-/tmp}" "${TEMP:-/tmp}" -name '*.log' ! -path "$WORK/smoke.log" -newer "$WORK/started" -type f 2>/dev/null | sort -u | while read -r log; do
  echo "== $log"
  tail -n 80 "$log"
done
exit 1
