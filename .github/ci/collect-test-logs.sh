#!/bin/bash
# The logs, timings and summary of the tests of SlicerAstro (test-app.sh), also
# when the tests did not finish: called at the end of test-app.sh, and by the
# workflow when test-app.sh was stopped (the time limit of the step or of the
# job). Can be run again: the files are written again.
#
#   collect-test-logs.sh <build dir> <work dir>
#
# Written in <work dir>:
#   ctest.log            the output of ctest (test-app.sh)
#   timings.txt          seconds, result, test: the slowest first
#   method-timings.txt   seconds, result, method of the Python tests (the lines
#                        "SlicerAstro test time" of SlicerAstroUnitTest.py):
#                        the slowest first
#   not-run.txt          the tests not started (time limit)
#   interrupted.txt      the tests started and not finished (step stopped)
#   problems.txt         the tests failed, timed out, crashed or interrupted
#   summary.md           the summary (also in the summary of the run)
#   logs/ctest/          Testing/Temporary of ctest: LastTest.log has the
#                        output of every test, the passed ones included
#   logs/application/    the log files of the application (Windows: the only
#                        output of the Python tests, the application has no
#                        console)
#   logs/crashes/        macOS: the crash reports, and their summaries
#   stacks/              test-watchdog.sh: the stacks of the long tests
# The diagnostics of each problem (its stacks, crash reports, the failures in
# the logs of the application) are printed. Exit 1 if a test failed, timed
# out, did not run or did not finish.
set -uo pipefail
BUILD=$(cd "$1" && pwd)
WORK=$(mkdir -p "$2" && cd "$2" && pwd)
CI_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS="$BUILD/Slicer-build/E/SlicerAstro"
PLATFORM=$(uname -s)
notice() { [ -n "${GITHUB_ACTIONS:-}" ] && echo "::notice title=$1::$2" || echo "== $1: $2"; }
error() { [ -n "${GITHUB_ACTIONS:-}" ] && echo "::error title=$1::$2" || echo "== ERROR $1: $2"; }
section() { echo; echo "================ $*"; }
[ -f "$WORK/started" ] || touch -t 197001010000 "$WORK/started"
[ -f "$WORK/ctest.log" ] || echo "(no output of ctest: the tests did not start)" > "$WORK/ctest.log"
LOG="$WORK/ctest.log"

# ctest: the output of every test (LastTest.log; LastTest.log.tmp while ctest
# runs: also kept when it is stopped)
mkdir -p "$WORK/logs/ctest"
cp -R "$TESTS/Testing/Temporary/." "$WORK/logs/ctest/" 2>/dev/null || true

# the results: "N/M Test #K: name ....   Passed   1.0 sec"; the time may be
# on the next line ("***Exception: Exit code 0x..."). Result: Passed, Skipped,
# Failed, Timeout, NotRun, or the first word after *** (Exception, SEGFAULT,
# ILLEGAL, ...).
awk '
function flush() { if (name != "") { printf "%9.2f  %-10s %s\n", time, result, name }; name = "" }
/Test +#[0-9]+: / {
  flush()
  for (i = 1; i <= NF; i++) if ($i ~ /^#[0-9]+:$/) { name = $(i + 1); break }
  result = "Passed"; time = -1
  if (match($0, /\*\*\*[A-Za-z_ ]+/)) {
    result = substr($0, RSTART + 3, RLENGTH - 3); sub(/ +$/, "", result)
    if (result ~ /^Not Run/) result = "NotRun"
    sub(/ .*/, "", result)
  }
  if (match($0, /[0-9.]+ sec/)) { time = substr($0, RSTART, RLENGTH - 4); flush() }
  next
}
name != "" && match($0, /[0-9.]+ sec/) { time = substr($0, RSTART, RLENGTH - 4); flush() }
END { flush() }' "$LOG" | sort -rn > "$WORK/timings.txt"

# the tests: all (the same choice as test-app.sh), finished, started
(cd "$TESTS" 2>/dev/null && ctest -C Release -N ${CTEST_INCLUDE:+-R "$CTEST_INCLUDE"} ${CTEST_EXCLUDE:+-E "$CTEST_EXCLUDE"} 2>/dev/null) \
  | sed -nE 's/^ *Test +#[0-9]+: ([^ ]+).*$/\1/p' | sort -u > "$WORK/all-tests.txt"
awk '{print $3}' "$WORK/timings.txt" | sort -u > "$WORK/finished-tests.txt"
sed -nE 's/^ *Start +[0-9]+: ([^ ]+).*$/\1/p' "$LOG" | sort -u > "$WORK/started-tests.txt"
comm -23 "$WORK/started-tests.txt" "$WORK/finished-tests.txt" > "$WORK/interrupted.txt"
comm -23 "$WORK/all-tests.txt" "$WORK/started-tests.txt" > "$WORK/not-run.txt"
awk '$2 != "Passed" && $2 != "Skipped" && $2 != "NotRun" {print $3 " (" $2 ")"}' "$WORK/timings.txt" > "$WORK/problems.txt"
sed 's/$/ (interrupted)/' "$WORK/interrupted.txt" >> "$WORK/problems.txt"
count() { grep -c . "$1" 2>/dev/null || true; }
nAll=$(count "$WORK/all-tests.txt"); nNotRun=$(count "$WORK/not-run.txt"); nProblems=$(count "$WORK/problems.txt")
nPassed=$(awk '$2 == "Passed"' "$WORK/timings.txt" | grep -c . || true)
nSkipped=$(awk '$2 == "Skipped"' "$WORK/timings.txt" | grep -c . || true)
finished=1
grep -qE 'tests passed|No tests were found' "$LOG" || finished=0

# the log files of the application written during the tests (also copied
# while the tests run by test-watchdog.sh: the application deletes its older
# logs)
"$CI_DIR/copy-app-logs.sh" "$BUILD" "$WORK"

# macOS: the crash reports of the run (written a few seconds after a crash)
if [ "$PLATFORM" = Darwin ]; then
  mkdir -p "$WORK/logs/crashes"
  find "$HOME/Library/Logs/DiagnosticReports" -type f -newer "$WORK/started" 2>/dev/null | while read -r report; do
    cp "$report" "$WORK/logs/crashes/" 2>/dev/null || true
    python3 "$CI_DIR/crash_report.py" "$report" > "$WORK/logs/crashes/$(basename "$report").txt" 2>&1 || true
  done
fi

# the Python test methods (SlicerAstroUnitTest.py: in the output of ctest,
# and on Windows only in the logs of the application, also on other systems:
# the same lines once)
methodLines() {
  cat "$WORK/logs/ctest/"LastTest*.log* "$WORK/logs/application/"*.log 2>/dev/null | tr -d '\r'
}
methodLines | grep -o 'SlicerAstro test time .*' | sort -u \
  | awk '{printf "%9.1f  %-10s %s\n", $4, $6, $7}' | sort -rn > "$WORK/method-timings.txt"

# the diagnostics of each problem: the method running (the last one started),
# the failures in the logs of the application, the last stacks, the crash
# reports
moduleOf() { local m=${1#py_}; echo "${m%%_test_*}"; }
# the output of a test in LastTest.log (the output of the tests that finished;
# the artifact has it whole, the job log the lines that explain a failure)
testOutput() {
  awk -v name="$1" '
  /^[0-9]+\/[0-9]+ Testing: / { grab = ($3 == name); output = 0; next }
  grab && /^Output:$/ { output = 1; getline; next }
  grab && /^<end of output>$/ { grab = 0; output = 0; next }
  grab && output { print }' "$WORK/logs/ctest/"LastTest*.log* 2>/dev/null | tr -d '\r'
}
# a native stack, readable in the job log: macOS sample, the deepest frames
# of the path of the main thread in more than half of the samples (where it
# spends its time) and the functions on the top of the stacks; gdb, the stack
# of the main thread
nativeSummary() {
  if grep -q '^Call graph:' "$1"; then
    awk '
    /^Call graph:/ { graph = 1; next }
    graph && /^ +[0-9]+ Thread_/ { if (thread++) exit; total = $1; next }
    graph && thread == 1 {
      line = $0; sub(/^[ +!:|]+/, "", line)
      split(line, f, " ")
      if (f[1] ~ /^[0-9]+$/ && f[1] + 0 > total / 2) path[++n] = line
    }
    END { start = n > 45 ? n - 45 : 1; if (n) print "the main thread, the deepest frames of its busiest path:"
          for (i = start; i <= n; i++) print "  " path[i] }' "$1" | cut -c1-220
    awk '/^Sort by top of stack/ { top = 1; print; next } top && /^$/ { exit } top' "$1" | head -26 | cut -c1-200
  elif grep -q '^Thread 1 ' "$1"; then
    awk '/^Thread 1 / { main = 1 } /^Thread [0-9]+ / && !/^Thread 1 / { main = 0 } main' "$1" | head -80 | cut -c1-220
  else
    head -120 "$1"
  fi
}
while read -r test _; do
  [ -n "$test" ] || continue
  module=$(moduleOf "$test")
  section "$test: diagnostics"
  started=$(methodLines | grep -o "SlicerAstro test started [0-9:]* $module\\.[^ ]*" | tail -1)
  [ -z "$started" ] || echo "the last method started: ${started#SlicerAstro test started }"
  testOutput "$test" > "$WORK/output.tmp"
  if [ -s "$WORK/output.tmp" ]; then
    echo "---- the output of the test ($(wc -l < "$WORK/output.tmp") lines, whole in the log of ctest): the errors"
    grep -n -i -B 2 -A 12 -E '^(FAIL|ERROR):|Traceback|Fatal Python error|AssertionError|error|fail|assert|abort|exception|segmentation' \
      "$WORK/output.tmp" | grep -v -E 'Performing Test|-- Looking for' | head -200
  fi
  # the logs of this test: the line "testname: <module>" or "testname:
  # <module>.<class>.<method>" of slicer.testing (Windows: CR LF)
  method=${test#py_"$module"}; method=${method#_}
  if [ -n "$method" ]; then pattern="testname: $module\\.[A-Za-z0-9_]+\\.$method[[:space:]]*\$"
  else pattern="testname: $module[[:space:]]*\$"; fi
  for log in $(grep -l -E -- "$pattern" "$WORK/logs/application/"*.log 2>/dev/null); do
    echo "---- log of the application: $(basename "$log")"
    grep -n -B 3 -A 25 -E '(^|- )(FAIL|ERROR):|Traceback|Fatal Python error|fatal exception|AssertionError|exit abnormally' "$log" \
      | tr -d '\r' | head -150
  done
  for stack in "$WORK/stacks/$test".txt; do
    [ -f "$stack" ] || continue
    echo "---- $(basename "$stack") (the last sample)"
    awk '/^---- /{n=NR} {line[NR]=$0} END {for (i = (n ? n : 1); i <= NR; i++) print line[i]}' "$stack" 2>/dev/null | head -120
  done
  for stack in "$WORK/stacks/$test"-native-*.txt; do
    [ -f "$stack" ] || continue
    echo "---- $(basename "$stack")"
    nativeSummary "$stack"
  done
done < "$WORK/problems.txt"
# the slow tests that passed: where their time goes, from the Python stacks
# of the watchdog (every 20 s after the first minute): the frames found most
# often in the samples (the share of the samples that have the frame, its
# function and the functions it calls)
profile() {
  awk '
  /^---- / { samples++; delete seen; next }
  samples && /^    [^ ].*\(.*:[0-9]+\)/ {
    frame = $0; sub(/^ +/, "", frame)
    if (!(frame in seen)) { seen[frame] = 1; count[frame]++ }
  }
  END {
    if (!samples) exit
    printf "%d samples\n", samples
    for (frame in count) printf "%5.0f%%  %s\n", 100 * count[frame] / samples, frame
  }' "$1" | { read -r header && echo "$header" && sort -rn | head -"${2:-15}"; }
}
awk '$2 == "Passed" && $1 >= 300 {print $3}' "$WORK/timings.txt" | while read -r test; do
  [ -f "$WORK/stacks/$test.txt" ] || continue
  section "$test: slow ($(awk -v t="$test" '$3 == t {printf "%.0f s", $1}' "$WORK/timings.txt")), its Python stacks"
  profile "$WORK/stacks/$test.txt" 15
done
# macOS: the native profiles of the tests over 2 minutes (test-watchdog.sh),
# the functions on the top of the stacks (folded in the job log)
if ls "$WORK/stacks/"*-profile-*.txt > /dev/null 2>&1; then
  [ -z "${GITHUB_ACTIONS:-}" ] || echo "::group::Native profiles of the tests over 2 minutes"
  for file in "$WORK/stacks/"*-profile-*.txt; do
    section "$(head -1 "$file" | sed 's/^== //')"
    awk '/^Sort by top of stack/ { top = 1; next } top && /^$/ { exit } top' "$file" | head -15 | cut -c1-200
  done
  [ -z "${GITHUB_ACTIONS:-}" ] || echo "::endgroup::"
fi
if ls "$WORK/logs/crashes/"*.txt > /dev/null 2>&1; then
  section "crash reports"
  for summary in "$WORK/logs/crashes/"*.txt; do echo "---- $(basename "$summary" .txt)"; head -60 "$summary"; done
fi

# the summary: in summary.md, in the summary of the run, in annotations
{
  echo "### Tests of SlicerAstro ($PLATFORM)"
  echo
  echo "$nPassed passed, $nSkipped skipped, $nProblems failed or interrupted, $nNotRun not run, of $nAll."
  [ "$finished" -eq 1 ] || echo "**ctest did not finish** (time limit of the step or of the job)."
  if [ "$nProblems" -gt 0 ]; then echo; echo "Problems:"; sed 's/^/- /' "$WORK/problems.txt"; fi
  if [ "$nNotRun" -gt 0 ]; then echo; echo "Not run (time limit): $(tr '\n' ' ' < "$WORK/not-run.txt")"; fi
  echo; echo "Slowest:"; echo; echo '| s | result | test |'; echo '|---:|---|---|'
  head -15 "$WORK/timings.txt" | awk '{printf "| %.0f | %s | %s |\n", $1, $2, $3}'
  if [ -s "$WORK/method-timings.txt" ]; then
    echo; echo "Slowest methods of the Python tests:"; echo; echo '| s | result | method |'; echo '|---:|---|---|'
    head -15 "$WORK/method-timings.txt" | awk '{printf "| %.0f | %s | %s |\n", $1, $2, $3}'
  fi
  echo; echo "Total time of the tests: $(awk '$1 > 0 {s += $1} END {printf "%.0f", s / 60}' "$WORK/timings.txt") min."
  echo "Logs: the artifact test-logs (LastTest.log: the output of every test; stacks/: the long tests)."
} > "$WORK/summary.md"
[ -z "${GITHUB_STEP_SUMMARY:-}" ] || cat "$WORK/summary.md" >> "$GITHUB_STEP_SUMMARY"
section "summary"; cat "$WORK/summary.md"
notice "Slowest tests ($PLATFORM)" "$(head -8 "$WORK/timings.txt" | awk '{printf "%s %.0fs; ", $3, $1}')"
oneLine="$nPassed passed, $nSkipped skipped of $nAll; $(tr '\n' ';' < "$WORK/problems.txt")"
[ "$nNotRun" -eq 0 ] || oneLine="$oneLine $nNotRun not run (time limit);"
[ "$finished" -eq 1 ] || oneLine="$oneLine ctest did not finish;"
rm -f "$WORK/output.tmp"
touch "$WORK/collected"
if [ "$nProblems" -eq 0 ] && [ "$nNotRun" -eq 0 ] && [ "$finished" -eq 1 ]; then
  notice "Tests of SlicerAstro ($PLATFORM)" "$oneLine"
  exit 0
fi
# an error in the summary of the run, also when the step may fail (releases)
error "Tests of SlicerAstro ($PLATFORM)" "$oneLine"
exit 1
