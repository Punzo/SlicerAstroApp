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
# time limits (GNU timeout; on macOS, without coreutils, the perl version of
# this folder)
TIMEOUT=$(command -v gtimeout || command -v timeout || true)
limit() {
  if [ -n "$TIMEOUT" ]; then "$TIMEOUT" --signal=KILL "$@"
  else perl "$CI_DIR/timeout.pl" --signal=KILL "$@"; fi
}
# no dialog of the leaks of VTK objects at exit on Windows (it waits for a
# click), the messages of Qt on the standard error also on macOS
export DASHBOARD_TEST_FROM_CTEST=1 QT_FORCE_STDERR_LOGGING=1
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
    # the DLLs of the package (check-windows-libraries.py, with pefile)
    if python -c "import pefile" 2> /dev/null; then
      python "$CI_DIR/check-windows-libraries.py" "$WORK/install" || LIBRARIES_FAILED=1
    fi
    if [ -n "${SMOKE_OPENGL_DIR:-}" ]; then
      # OpenGL of Mesa next to the executables (windows-mesa.sh)
      cp "$SMOKE_OPENGL_DIR"/*.dll "$WORK/install/bin/"
      export GALLIUM_DRIVER=llvmpipe
    fi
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
# the output in a file, not a pipe: a process left by the application would
# keep a pipe open (and this script waiting)
set +e
limit 900 ${RUN[@]+"${RUN[@]}"} "$APP" --no-splash --testing --python-script "$SCRIPT" > "$WORK/smoke.log" 2>&1
status=$?
set -e
cat "$WORK/smoke.log"
# the log files of the application written by this run: on Windows the
# application has no console, and the results are only in its log file
app_logs() {
  find "$HOME" "${TMPDIR:-/tmp}" "${TEMP:-/tmp}" -name '*.log' ! -path "$WORK/smoke.log" -newer "$WORK/started" -type f 2>/dev/null | sort -u
}
if ! grep -q 'SMOKE ' "$WORK/smoke.log"; then
  app_logs | while read -r log; do grep -h 'SMOKE ' "$log" || true; done
fi
passed() {
  # grep on the files, not in a pipeline: grep stops reading at the first
  # match, and with pipefail the pipeline would fail (SIGPIPE of the writer)
  grep -qE '(^|- )SMOKE PASSED' "$WORK/smoke.log" && return 0
  while read -r log; do
    grep -qE '(^|- )SMOKE PASSED' "$log" && return 0
  done < <(app_logs)
  return 1
}
if [ "$status" -eq 0 ] && passed; then
  if [ -n "${LIBRARIES_FAILED:-}" ]; then
    echo "== Smoke test passed, but DLLs of the package are not found (above)"
    exit 1
  fi
  exit 0
fi

# diagnostics of the failure
echo "== Smoke test failed (exit code $status)"
case "$(uname -s)" in
  Darwin*)
    BUNDLE=${APP%/Contents/MacOS/*}
    echo "== code signature"
    codesign --verify --deep --strict -vvvv "$BUNDLE" 2>&1 | tail -20 || true
    python3 "$CI_DIR/macos_signatures.py" "$BUNDLE" || true
    file "$BUNDLE"/Contents/MacOS/* "$BUNDLE"/Contents/bin/* 2>/dev/null || true
    # the launcher (CTKAppLauncher) is an x86_64 program: Rosetta 2 on arm64
    if /usr/bin/arch -x86_64 /usr/bin/true 2>/dev/null; then echo "Rosetta 2: available"; else echo "Rosetta 2: not available"; fi
    # the crash reports are written a few seconds after the crash
    # (not only the one of timeout, which ends with the signal of the application)
    for _ in $(seq 12); do
      reports=$(find "$REAL_HOME/Library/Logs/DiagnosticReports" -newer "$WORK/started" -type f 2>/dev/null || true)
      echo "$reports" | grep -qvE '/g?timeout-|^$' && break
      sleep 5
    done
    for report in $reports; do
      echo "== crash report $report"
      python3 "$CI_DIR/crash_report.py" "$report" || head -c 6000 "$report"
    done
    echo "== system log of the application"
    /usr/bin/log show --style compact --last 5m --predicate 'process BEGINSWITH "SlicerAstro" OR process == "PythonSlicer" OR process == "python-real"' 2>/dev/null | tail -n 80 || true
    ;;
esac
app_logs | while read -r log; do
  echo "== $log"
  if [ "$(wc -l < "$log")" -gt 140 ]; then
    head -n 60 "$log"
    echo "[...]"
  fi
  tail -n 80 "$log"
done
exit 1
