#!/bin/bash
# The application of the package started as a user starts it: not with
# --testing (the smoke test), so the AstroWorkbench opens, with the splash
# screen and a clean home folder. startup_test.py checks the time to the open
# AstroWorkbench and the responsiveness of the interface (the longest stall of
# its event loop) during the startup and while the pages of the rail open.
#
# A hang is diagnosed before the application is stopped: the native stacks of
# its processes (macOS sample, Linux gdb when installed) and their Python
# stacks (faulthandler on SIGABRT on Linux and macOS, which also writes the
# crash report of macOS; py-spy on Windows when installed).
#
#   startup-test.sh <work dir of smoke-test.sh>
#
# The application is the one smoke-test.sh extracted, installed or copied in
# that work dir. STARTUP_LIMIT (seconds to the open AstroWorkbench, default
# 300) and STARTUP_STALL_LIMIT (longest stall, default 15 s): see
# startup_test.py.
set -euo pipefail
WORK=$(cd "$1" && pwd)
CI_DIR="$(cd "$(dirname "$0")" && pwd)"
SCRIPT="$CI_DIR/startup_test.py"
REAL_HOME=$HOME
export STARTUP_LIMIT=${STARTUP_LIMIT:-300} STARTUP_STALL_LIMIT=${STARTUP_STALL_LIMIT:-15}
# the hang: no end 120 s after the limits of the AstroWorkbench and of the
# sample (the pages of the rail, the settling and the exit take about a
# minute)
STARTUP_SAMPLE_LIMIT=${STARTUP_SAMPLE_LIMIT:-300}
export STARTUP_SAMPLE_LIMIT
HANG=$((STARTUP_LIMIT + STARTUP_SAMPLE_LIMIT + 120))
# no dialog of the leaks of VTK objects at exit on Windows, the messages of Qt
# on the standard error also on macOS, the Python stacks on SIGABRT
export DASHBOARD_TEST_FROM_CTEST=1 QT_FORCE_STDERR_LOGGING=1 PYTHONFAULTHANDLER=1
OUT="$WORK/startup"
# the results of an earlier run moved aside (nothing removed)
if [ -e "$OUT" ]; then mv "$OUT" "$(mktemp -d "$WORK/startup.earlier.XXXXXX")/"; fi
mkdir -p "$OUT/home"
# the screenshots of startup_test.py
export STARTUP_OUT="$OUT"
export HOME="$OUT/home" USERPROFILE="$OUT/home" APPDATA="$OUT/home/AppData/Roaming" LOCALAPPDATA="$OUT/home/AppData/Local"
mkdir -p "$APPDATA" "$LOCALAPPDATA"

RUN=()
case "$(uname -s)" in
  Linux*)
    APP=$(find "$WORK" -maxdepth 2 -type f -name SlicerAstro -perm -u+x | head -1)
    if [ -z "${DISPLAY:-}" ]; then RUN=(xvfb-run -a -s "-screen 0 1600x1000x24"); fi
    export QT_QPA_PLATFORM=xcb
    ;;
  MINGW*|MSYS*|CYGWIN*)
    APP=$(find "$WORK/install" -maxdepth 1 -name SlicerAstro.exe 2>/dev/null | head -1)
    # the OpenGL of Mesa copied next to the executables by smoke-test.sh
    if [ -f "$WORK/install/bin/opengl32.dll" ]; then export GALLIUM_DRIVER=llvmpipe; fi
    ;;
  Darwin*)
    APP=$(find "$WORK" -maxdepth 4 -path '*.app/Contents/MacOS/SlicerAstro' | head -1)
    ;;
esac
if [ -z "${APP:-}" ]; then
  echo "No application in $WORK: run smoke-test.sh first"
  exit 1
fi
INSTALL=$(dirname "$APP")
case "$(uname -s)" in Darwin*) INSTALL=${APP%/Contents/MacOS/*} ;; esac

# the processes of the application (launcher, application, workers): their
# command is in the installation
appProcesses() {
  ps -A -ww -o pid= -o command= 2>/dev/null | sed -E 's/^ *//' | grep -F "$INSTALL" | grep -v -e startup-test.sh -e grep || true
}

hangDiagnostics() {
  echo "== The application did not end ${HANG} s after the launch: stacks of its processes"
  case "$(uname -s)" in
    Darwin*|Linux*)
      SUDO=()
      if sudo -n true 2>/dev/null; then SUDO=(sudo -n); fi
      # the state of the processes (e.g. U: waiting in the kernel); on macOS
      # the screen (a dialog of Gatekeeper). (pgrep has no state nor time.)
      # shellcheck disable=SC2009
      ps -A -ww -o pid,stat,etime,rss,command | grep -F -e "$INSTALL" -e " PID " | grep -v -e startup-test.sh -e grep || true
      case "$(uname -s)" in
        Darwin*) screencapture -x "$OUT/screen-hang.png" 2>/dev/null && echo "(screen in screen-hang.png)" || echo "(no screenshot)" ;;
      esac
      appProcesses | while read -r pid command; do
        echo "== process $pid: $command"
        case "$(uname -s)" in
          Darwin*) sample "$pid" 3 -mayDie 2>&1 | sed -n '1,/^Binary Images/p' | head -n 400 || true ;;
          Linux*)
            if command -v gdb > /dev/null; then
              "${SUDO[@]}" gdb -p "$pid" -batch -ex "set pagination off" -ex "thread apply all bt 40" 2>&1 | grep -vE '^\[New LWP|^warning:' | head -n 400 || true
            else
              echo "(gdb not installed: no native stacks)"
            fi ;;
        esac
      done
      # the Python stacks of every thread (faulthandler) in the output of the
      # application, and on macOS its crash report
      appProcesses | while read -r pid command; do kill -ABRT "$pid" 2>/dev/null || true; done
      sleep 10
      ;;
    *)
      # Windows: the Python stacks with py-spy (pip, outside the work dir)
      TOOLS="$(dirname "$WORK")/startup-tools"
      if [ ! -x "$TOOLS/Scripts/py-spy.exe" ]; then
        { python -m venv "$TOOLS" && "$TOOLS/Scripts/python" -m pip install -q --disable-pip-version-check py-spy; } > /dev/null 2>&1 || true
      fi
      for pid in $(powershell -NoProfile -Command "(Get-Process | Where-Object { \$_.Path -like '$(cygpath -w "$INSTALL")*' }).Id" 2>/dev/null | tr -d '\r'); do
        echo "== process $pid"
        "$TOOLS/Scripts/py-spy.exe" dump --pid "$pid" 2>&1 | head -n 400 || echo "(py-spy not available)"
      done
      ;;
  esac
}

stopApplication() {
  appProcesses | while read -r pid command; do kill -KILL "$pid" 2>/dev/null || true; done
  case "$(uname -s)" in
    MINGW*|MSYS*|CYGWIN*)
      powershell -NoProfile -Command "Get-Process | Where-Object { \$_.Path -like '$(cygpath -w "$INSTALL")*' } | Stop-Process -Force" 2>/dev/null || true ;;
  esac
}

# macOS: what decides whether and how the application starts (the system,
# Rosetta 2 for the launcher, the GPU, the signatures, Gatekeeper and the
# quarantine), in macos-info.txt
# (best effort: a diagnostic that fails must not stop the test, hence a
# subshell without -e and pipefail)
macosInfo() (
  set +e +o pipefail
  # the application next to the launcher (CFBundleExecutable)
  local real="$INSTALL/Contents/MacOS/SlicerAstroApp-real"
  {
    echo "== system"; sw_vers; uname -m; sysctl -n machdep.cpu.brand_string hw.model hw.memsize 2>/dev/null
    if /usr/bin/arch -x86_64 /usr/bin/true 2>/dev/null; then echo "Rosetta 2: available"; else echo "Rosetta 2: not available"; fi
    echo "== GPU"; system_profiler SPDisplaysDataType 2>/dev/null | head -n 30
    echo "== executables"; file "$APP" "$real" 2>&1
    echo "== minimum macOS (LC_BUILD_VERSION)"
    for exe in "$APP" "$real"; do otool -l "$exe" 2>/dev/null | grep -A4 LC_BUILD_VERSION | grep -E 'minos|sdk' | sed "s|^|$(basename "$exe"): |"; done
    /usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "$INSTALL/Contents/Info.plist" 2>&1 | sed 's/^/LSMinimumSystemVersion: /'
    echo "== signature"; codesign -dv "$INSTALL" 2>&1 | head -n 12
    if verify=$(codesign --verify --deep --strict "$INSTALL" 2>&1); then
      echo "codesign --verify --deep --strict: ok"
    else
      echo "codesign --verify --deep --strict: FAILED"; echo "$verify" | tail -n 10
    fi
    echo "== Gatekeeper (as for a download)"; spctl --assess --type execute -vv "$INSTALL" 2>&1 | head -n 5
    echo "== extended attributes (quarantine)"; xattr -l "$INSTALL" 2>&1 | head -n 5
  } > "$OUT/macos-info.txt" 2>&1
  cat "$OUT/macos-info.txt"
)
case "$(uname -s)" in Darwin*) macosInfo ;; esac

# a native profile of the application while it starts (5 s), at 60 and 180 s
# when the AstroWorkbench is not open yet: where a slow startup spends its time
profileStartup() {
  local at=$1 file="$OUT/profile-${1}s.txt"
  echo "== Not open ${at} s after the launch: native profile (5 s) in $(basename "$file")"
  appProcesses | while read -r pid command; do
    echo "== process $pid: $command" >> "$file"
    case "$(uname -s)" in
      Darwin*) sample "$pid" 5 -mayDie >> "$file" 2>&1 || true ;;
      Linux*) command -v gdb > /dev/null && gdb -p "$pid" -batch -ex "set pagination off" -ex "thread apply all bt 30" >> "$file" 2>&1 || true ;;
    esac
  done
}

echo "== Startup of $APP (as a user: the AstroWorkbench, the splash screen; limits: open in ${STARTUP_LIMIT} s, stalls under ${STARTUP_STALL_LIMIT} s)"
touch "$OUT/started"
STARTUP_T0=$(date +%s)
export STARTUP_T0
# the output in a file, not a pipe: a process left by the application would
# keep a pipe open
set +e
${RUN[@]+"${RUN[@]}"} "$APP" --python-script "$SCRIPT" > "$OUT/startup.log" 2>&1 &
PID=$!
hung=
profiled=
while kill -0 "$PID" 2>/dev/null; do
  elapsed=$(( $(date +%s) - STARTUP_T0 ))
  if [ "$elapsed" -ge "$HANG" ]; then
    hung=1
    hangDiagnostics 2>&1 | tee "$OUT/hang-stacks.txt"
    stopApplication
    kill -KILL "$PID" 2>/dev/null
    break
  fi
  if ! grep -q 'AstroWorkbench open' "$OUT/startup.log" 2>/dev/null; then
    for at in 60 180; do
      if [ "$elapsed" -ge "$at" ] && ! grep -qw "$at" <<< "$profiled"; then
        profiled="$profiled $at"
        profileStartup "$at"
      fi
    done
  fi
  sleep 2
done
wait "$PID"
status=$?
set -e
cat "$OUT/startup.log"

# the log files of the application written by this run (on Windows the
# application has no console: the results are only in its log file)
app_logs() {
  # (find fails on a folder it cannot read: the logs it found are kept)
  { find "$HOME" "${TMPDIR:-/tmp}" "${TEMP:-/tmp}" -name '*.log' ! -path "$OUT/startup.log" -newer "$OUT/started" -type f 2>/dev/null || true; } | sort -u
}
results() {
  grep -hE '(^|- )STARTUP ' "$OUT/startup.log" 2>/dev/null || true
  app_logs | while read -r log; do grep -hE '(^|- )STARTUP ' "$log" || true; done
}
if ! grep -q 'STARTUP ' "$OUT/startup.log"; then results; fi
summary=$(results | sed -nE 's/.*STARTUP summary: //p' | tail -1)
if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  echo "Startup of the application ($(uname -s) $(uname -m)): ${summary:-no result}" >> "$GITHUB_STEP_SUMMARY"
fi
# the logs of the application and the crash reports of macOS with the
# results (uploaded by the workflow)
mkdir -p "$OUT/logs"
app_logs | while read -r log; do cp "$log" "$OUT/logs/" 2>/dev/null || true; done
case "$(uname -s)" in
  Darwin*)
    sleep 5
    find "$REAL_HOME/Library/Logs/DiagnosticReports" -newer "$OUT/started" -type f -exec cp {} "$OUT/logs/" \; 2>/dev/null || true
    /usr/bin/log show --style compact --start "$(date -r "$STARTUP_T0" '+%Y-%m-%d %H:%M:%S')" \
      --predicate 'process BEGINSWITH "SlicerAstro" OR process == "PythonSlicer" OR process == "python-real" OR (process == "syspolicyd" OR process == "amfid") AND eventMessage CONTAINS "SlicerAstro"' \
      > "$OUT/logs/system.log" 2>/dev/null || true
    # what decides whether an executable starts: Gatekeeper and XProtect
    # (syspolicyd, XprotectService), the signatures (amfid), Rosetta 2
    # (oahd), the dialogs of Gatekeeper (CoreServicesUIAgent), the kernel
    /usr/bin/log show --style compact --start "$(date -r "$STARTUP_T0" '+%Y-%m-%d %H:%M:%S')" \
      --predicate 'process IN {"syspolicyd", "amfid", "oahd", "XprotectService", "CoreServicesUIAgent", "taskgated"} OR (process == "kernel" AND (eventMessage CONTAINS[c] "SlicerAstro" OR eventMessage CONTAINS[c] "quarantine" OR eventMessage CONTAINS[c] "code sign"))' \
      > "$OUT/logs/launch-policy.log" 2>/dev/null || true
    ;;
esac
# (grep -q on a pipe would stop the writer early: its SIGPIPE fails the
# pipeline in pipefail mode)
if [ -z "$hung" ] && [ "$status" -eq 0 ] && grep -qE '(^|- )STARTUP PASSED' <<< "$(results)"; then
  exit 0
fi

echo "== Startup test failed (exit code $status${hung:+, hung})"
case "$(uname -s)" in
  Darwin*)
    # the crash reports are written a few seconds after the crash
    for _ in $(seq 12); do
      reports=$(find "$REAL_HOME/Library/Logs/DiagnosticReports" -newer "$OUT/started" -type f 2>/dev/null || true)
      [ -n "$reports" ] && break
      sleep 5
    done
    for report in $reports; do
      echo "== crash report $report"
      python3 "$CI_DIR/crash_report.py" "$report" || head -c 6000 "$report"
    done
    echo "== system log of the application"
    /usr/bin/log show --style compact --last 10m --predicate 'process BEGINSWITH "SlicerAstro" OR process == "PythonSlicer" OR process == "python-real"' 2>/dev/null | tail -n 80 || true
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
