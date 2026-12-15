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
set -euo pipefail
BUILD=$(cd "$1" && pwd)
WORK=$(mkdir -p "$2" && cd "$2" && pwd)
TESTS="$BUILD/Slicer-build/E/SlicerAstro"
[ -f "$TESTS/CTestTestfile.cmake" ] || { echo "No tests in $TESTS (built with TESTS=ON?)" >&2; exit 1; }
notice() { [ -n "${GITHUB_ACTIONS:-}" ] && echo "::notice title=$1::$2" || echo "== $1: $2"; }

# no dialog of the leaks of VTK objects at exit on Windows (it waits for a
# click), the messages of Qt on the standard error also on macOS
export DASHBOARD_TEST_FROM_CTEST=1 QT_FORCE_STDERR_LOGGING=1
export SLICERASTRO_COMPRESS_MOUSE_MOVES=0
RUN=()
JOBS_TESTS=1
case "$(uname -s)" in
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
esac

cd "$TESTS"
status=0
${RUN[@]+"${RUN[@]}"} ctest -C Release -j "$JOBS_TESTS" --output-on-failure --timeout 1800 \
  --output-log "$WORK/ctest-full.log" ${CTEST_EXCLUDE:+-E "$CTEST_EXCLUDE"} 2>&1 | tee "$WORK/ctest.log" || status=$?
cp -R "$TESTS/Testing/Temporary" "$WORK/logs" 2>/dev/null || true
summary="$(grep -E 'tests passed|No tests were found' "$WORK/ctest.log" | tail -1) $(grep -E '^\s+[0-9]+ - .*\((Failed|Timeout|Not Run|SEGFAULT|Exception)' "$WORK/ctest.log" | tr -s ' ' | tr '\n' ';')"
if [ "$status" -eq 0 ]; then
  notice "Tests of SlicerAstro ($(uname -s))" "$summary"
else
  # an error in the summary of the run, also when the step may fail (releases)
  echo "::error title=Tests of SlicerAstro ($(uname -s))::$summary"
fi
exit $status
