#!/bin/bash
# The tests of SlicerAstro in the build tree of the application (build-app.sh
# with TESTS=ON): ctest in <build dir>/Slicer-build/E/SlicerAstro, on Linux,
# Windows and macOS. Run after the packaging: nothing added here (the OpenGL
# of Mesa on Windows) goes into the packages.
#
#   test-app.sh <build dir> <work dir>
#
# Environment:
#   TEST_OPENGL_DIR   Windows: the OpenGL of Mesa (windows-mesa.sh), copied next
#                     to the executables (the runners have no GPU)
#   CTEST_EXCLUDE     regular expression of tests not run (default: none)
#   CTEST_INCLUDE     regular expression of the only tests run (default: all)
#   TEST_TIME_LIMIT   minutes after which the tests stop (ctest --stop-time),
#                     shorter than the time limit of the step (default: none)
#   JOB_DEADLINE      the end of the job (seconds since 1970, UTC): the tests
#                     stop TEST_LOG_MINUTES before it (default: none)
#   TEST_LOG_MINUTES  minutes kept after the tests for the logs (default: 10)
#   SLICERASTRO_TEST_GPU  1 compares the GPU smoothing with the CPU on every
#                     renderer, 0 on none, unset on all but the virtual GPUs
#                     and Apple's OpenGL (AstroSmoothingSelfTest.py)
#
# The tests stop at the earlier of the two limits: then the logs, the timings
# and the summary (collect-test-logs.sh) are written also when the tests do not
# finish. If this script is stopped anyway (the time limit of the step or of
# the job), the workflow runs collect-test-logs.sh again.
#
# Written in <work dir> (collect-test-logs.sh): ctest.log, timings.txt,
# not-run.txt, summary.md, logs/ (ctest, the application, the crash reports),
# stacks/ (test-watchdog.sh: the stacks of the tests that run long).
set -euo pipefail
BUILD=$(cd "$1" && pwd)
WORK=$(mkdir -p "$2" && cd "$2" && pwd)
CI_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS="$BUILD/Slicer-build/E/SlicerAstro"
[ -f "$TESTS/CTestTestfile.cmake" ] || { echo "No tests in $TESTS (built with TESTS=ON?)" >&2; exit 1; }
PLATFORM=$(uname -s)
rm -f "$WORK/collected"
touch "$WORK/started"

# no dialog of the leaks of VTK objects at exit on Windows (it waits for a
# click), the messages of Qt on the standard error also on macOS
export DASHBOARD_TEST_FROM_CTEST=1 QT_FORCE_STDERR_LOGGING=1
export SLICERASTRO_COMPRESS_MOUSE_MOVES=0
# a crash of a test: the Python stack of every thread on the standard error
# (faulthandler), and the output written before it (not in a buffer)
export PYTHONFAULTHANDLER=1 PYTHONUNBUFFERED=1
RUN=()
JOBS_TESTS=1
case "$PLATFORM" in
  Linux*)
    # the GUI tests run on their own Xvfb displays (SLICERASTRO_TEST_DISPLAYS,
    # Xvfb found at configure time): 4 at a time on the 4 cores of the runner
    export QT_QPA_PLATFORM=xcb
    if [ -z "${DISPLAY:-}" ]; then RUN=(xvfb-run -a -s "-screen 0 1600x1000x24"); fi
    JOBS_TESTS=4
    ;;
  MINGW*|MSYS*|CYGWIN*)
    # one GUI test at a time on the desktop of the runner
    if [ -n "${TEST_OPENGL_DIR:-}" ]; then
      cp "$TEST_OPENGL_DIR"/*.dll "$BUILD/Slicer-build/bin/"
      export GALLIUM_DRIVER=llvmpipe
    fi
    ;;
  Darwin*)
    # App Nap: macOS slows down an application in the background (its timers
    # and its priority: on Apple silicon only the efficiency cores), as the
    # tests started by ctest. Off for the application, and for every
    # application on the runners (CI).
    plist="$BUILD/Slicer-build/bin/SlicerAstro.app/Contents/Info.plist"
    bundle=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$plist" 2>/dev/null || true)
    [ -z "$bundle" ] || defaults write "$bundle" NSAppSleepDisabled -bool YES
    if [ -n "${GITHUB_ACTIONS:-}" ]; then
      defaults write NSGlobalDomain NSAppSleepDisabled -bool YES
    fi
    echo "== App Nap off for ${bundle:-the application (bundle not found)}${GITHUB_ACTIONS:+ and the runner}"
    # no sleep of the display or of the system during the tests
    caffeinate -dims -w $$ &
    ;;
esac

# the time limit: the earlier of TEST_TIME_LIMIT and of the end of the job
# less the time of the logs; a time of the day for ctest (below; GNU date, or
# BSD date on macOS)
now=$(date -u +%s)
stopAt=
[ -z "${TEST_TIME_LIMIT:-}" ] || stopAt=$((now + TEST_TIME_LIMIT * 60))
if [ -n "${JOB_DEADLINE:-}" ]; then
  jobStop=$((JOB_DEADLINE - ${TEST_LOG_MINUTES:-10} * 60))
  if [ -z "$stopAt" ] || [ "$jobStop" -lt "$stopAt" ]; then stopAt=$jobStop; fi
fi
STOP=()
if [ -n "$stopAt" ]; then
  minutes=$(( (stopAt - now) / 60 ))
  if [ "$minutes" -lt 5 ]; then
    echo "::error title=Tests of SlicerAstro ($PLATFORM)::no time left for the tests ($minutes min before the end of the job)"
    echo "no time left for the tests ($minutes min)" > "$WORK/ctest.log"
    "$CI_DIR/collect-test-logs.sh" "$BUILD" "$WORK" || true
    exit 1
  fi
  # the local time of the day, without a time zone: ctest appends the offset
  # of the local zone itself, and with a zone in the argument ("+0000",
  # "UTC") it never stops (CMake 3.28 and 4)
  stop=$(date -d "@$stopAt" +%H:%M:%S 2>/dev/null || date -r "$stopAt" +%H:%M:%S)
  STOP=(--stop-time "$stop")
  echo "== The tests stop at $stop (local time, $(date +%Z)), in $minutes min"
fi

# the stacks of the tests that run long (where the time goes, where a test
# waits), until the end of this script
"$CI_DIR/test-watchdog.sh" "$BUILD" "$WORK" $$ &
watchdog=$!
trap 'kill $watchdog 2>/dev/null || true' EXIT

# the time limit of each test: SlicerAstro_TEST_TIMEOUT (configuration)
cd "$TESTS"
status=0
${RUN[@]+"${RUN[@]}"} ctest -C Release -j "$JOBS_TESTS" --output-on-failure ${STOP[@]+"${STOP[@]}"} \
  --output-log "$WORK/ctest-full.log" ${CTEST_INCLUDE:+-R "$CTEST_INCLUDE"} ${CTEST_EXCLUDE:+-E "$CTEST_EXCLUDE"} 2>&1 | tee "$WORK/ctest.log" || status=$?
kill $watchdog 2>/dev/null || true

# the logs, the timings, the summary; failed if a test failed or did not run
"$CI_DIR/collect-test-logs.sh" "$BUILD" "$WORK" || { [ "$status" -ne 0 ] || status=1; }
exit $status
