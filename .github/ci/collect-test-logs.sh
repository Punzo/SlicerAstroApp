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

# the log files of the application written during the tests (the temporary
# folders; Windows: the only output of the Python tests)
mkdir -p "$WORK/logs/application"
index=0
for dir in "${TMPDIR:-}" "${TEMP:-}" "${TMP:-}" "${LOCALAPPDATA:+$LOCALAPPDATA/Temp}" /tmp; do
  [ -n "$dir" ] && [ -d "$dir" ] && find "$dir" -maxdepth 3 -name '*.log' -type f -newer "$WORK/started" 2>/dev/null
done | sort -u | while read -r log; do
  case "$log" in "$WORK"/*|"$TESTS"/*) continue ;; esac
  index=$((index + 1))
  cp "$log" "$WORK/logs/application/$(printf '%03d' $index)-$(basename "$log")" 2>/dev/null || true
done

# macOS: the crash reports of the run (written a few seconds after a crash)
if [ "$PLATFORM" = Darwin ]; then
  mkdir -p "$WORK/logs/crashes"
  find "$HOME/Library/Logs/DiagnosticReports" -type f -newer "$WORK/started" 2>/dev/null | while read -r report; do
    cp "$report" "$WORK/logs/crashes/" 2>/dev/null || true
    python3 "$CI_DIR/crash_report.py" "$report" > "$WORK/logs/crashes/$(basename "$report").txt" 2>&1 || true
  done
fi

# the diagnostics of each problem: the failures in the logs of the
# application, the last stacks, the crash reports
moduleOf() { local m=${1#py_}; echo "${m%%_test_*}"; }
while read -r test _; do
  [ -n "$test" ] || continue
  module=$(moduleOf "$test")
  section "$test: diagnostics"
  for log in $(grep -l -- "$module" "$WORK/logs/application/"*.log 2>/dev/null); do
    echo "---- log of the application: $(basename "$log")"
    grep -n -B 3 -A 25 -E '^(FAIL|ERROR):|Traceback|Fatal Python error|AssertionError|exit abnormally' "$log" | head -150
  done
  for stack in "$WORK/stacks/$test".txt "$WORK/stacks/$test"-native-*.txt; do
    [ -f "$stack" ] || continue
    echo "---- $(basename "$stack") (the last sample)"
    awk '/^---- /{n=NR} {line[NR]=$0} END {for (i = (n ? n : 1); i <= NR; i++) print line[i]}' "$stack" | head -120
  done
done < "$WORK/problems.txt"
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
  echo; echo "Total time of the tests: $(awk '$1 > 0 {s += $1} END {printf "%.0f", s / 60}' "$WORK/timings.txt") min."
  echo "Logs: the artifact test-logs (LastTest.log: the output of every test; stacks/: the long tests)."
} > "$WORK/summary.md"
[ -z "${GITHUB_STEP_SUMMARY:-}" ] || cat "$WORK/summary.md" >> "$GITHUB_STEP_SUMMARY"
section "summary"; cat "$WORK/summary.md"
notice "Slowest tests ($PLATFORM)" "$(head -8 "$WORK/timings.txt" | awk '{printf "%s %.0fs; ", $3, $1}')"
oneLine="$nPassed passed, $nSkipped skipped of $nAll; $(tr '\n' ';' < "$WORK/problems.txt")"
[ "$nNotRun" -eq 0 ] || oneLine="$oneLine $nNotRun not run (time limit);"
[ "$finished" -eq 1 ] || oneLine="$oneLine ctest did not finish;"
touch "$WORK/collected"
if [ "$nProblems" -eq 0 ] && [ "$nNotRun" -eq 0 ] && [ "$finished" -eq 1 ]; then
  notice "Tests of SlicerAstro ($PLATFORM)" "$oneLine"
  exit 0
fi
# an error in the summary of the run, also when the step may fail (releases)
error "Tests of SlicerAstro ($PLATFORM)" "$oneLine"
exit 1
