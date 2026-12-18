#!/bin/bash
# The log files of the application written since the tests started (in the
# temporary folders), copied into <work dir>/logs/application/: on Windows the
# only output of the Python tests (the application has no console). The
# application keeps only its last log files and deletes the older ones when it
# starts: test-watchdog.sh calls this while the tests run, collect-test-logs.sh
# at the end. A log is copied once, and again while it grows (the running
# test); the copies are numbered in the order they are found.
#
#   copy-app-logs.sh <build dir> <work dir>
set -uo pipefail
BUILD=$1
WORK=$2
TESTS="$BUILD/Slicer-build/E/SlicerAstro"
DEST="$WORK/logs/application"
mkdir -p "$DEST"
[ -f "$WORK/started" ] || exit 0

# the temporary folders (Windows: TEMP, TMP and LOCALAPPDATA\Temp are the same
# folder, in other spellings: a log is known by its name)
for dir in "${TMPDIR:-}" "${TEMP:-}" "${TMP:-}" "${LOCALAPPDATA:+$LOCALAPPDATA/Temp}" /tmp; do
  [ -n "$dir" ] && [ -d "$dir" ] && find "$dir" -maxdepth 3 -name '*.log' -type f -newer "$WORK/started" 2>/dev/null
done | sort | while read -r log; do
  case "$log" in "$WORK"/*|"$TESTS"/*|"$BUILD"/*) continue ;; esac
  name=$(basename "$log")
  copy=
  for existing in "$DEST"/*-"$name"; do
    [ -f "$existing" ] && copy=$existing && break
  done
  if [ -z "$copy" ]; then
    count=$(find "$DEST" -maxdepth 1 -type f -name '*.log' | wc -l)
    copy="$DEST/$(printf '%03d' $((count + 1)))-$name"
  elif [ ! "$log" -nt "$copy" ]; then
    continue
  fi
  cp -p "$log" "$copy" 2>/dev/null || true
done
exit 0
