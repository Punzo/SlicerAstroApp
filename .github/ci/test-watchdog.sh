#!/bin/bash
# The stacks of the tests of SlicerAstro that run long: where their time goes
# (slow tests), where they wait (time-outs). Started by test-app.sh, in the
# background, until <pid> ends.
#
#   test-watchdog.sh <build dir> <work dir> <pid>
#
# Every WATCHDOG_INTERVAL seconds (default 20), for each process of the build
# tree (the application and the C++ tests) running for more than
# STACK_AFTER seconds (default 60):
#   - the Python stack of every thread (py-spy dump), every STACK_EVERY
#     seconds (default 60): <work dir>/stacks/<test>.txt;
#   - the native stack of every thread, once at NATIVE_AFTER seconds (default
#     780, before the time-out of the tests, 900 s): macOS sample, Linux gdb
#     (when installed): <work dir>/stacks/<test>-native-<pid>.txt.
# Linux and macOS (Windows: not yet). py-spy is installed in a virtual
# environment next to the work dir (pip); without it, only the native stacks.
set -uo pipefail
BUILD=$(cd "$1" && pwd)
WORK=$2
PARENT=$3
INTERVAL=${WATCHDOG_INTERVAL:-20}
STACK_AFTER=${STACK_AFTER:-60}
STACK_EVERY=${STACK_EVERY:-60}
NATIVE_AFTER=${NATIVE_AFTER:-780}
STACKS="$WORK/stacks"
mkdir -p "$STACKS"
log() { echo "$(date -u +%H:%M:%S) $*" >> "$STACKS/watchdog.log"; }

case "$(uname -s)" in
  Linux*|Darwin*) ;;
  *) log "no watchdog on $(uname -s)"; exit 0 ;;
esac

# root for py-spy on macOS, and on Linux where ptrace is restricted (Ubuntu:
# ptrace_scope 1); the runners have sudo without a password
SUDO=()
if sudo -n true 2>/dev/null; then SUDO=(sudo -n); fi

# py-spy (outside the work dir, which is uploaded)
TOOLS="$(dirname "$WORK")/test-tools"
PYSPY=$(command -v py-spy || true)
if [ -z "$PYSPY" ]; then
  if [ ! -x "$TOOLS/py-spy/bin/py-spy" ]; then
    { python3 -m venv "$TOOLS/py-spy" && "$TOOLS/py-spy/bin/pip" install -q --disable-pip-version-check py-spy; } >> "$STACKS/watchdog.log" 2>&1 \
      || log "py-spy not installed: native stacks only"
  fi
  [ -x "$TOOLS/py-spy/bin/py-spy" ] && PYSPY="$TOOLS/py-spy/bin/py-spy"
fi
GDB=$(command -v gdb || true)
log "watchdog: py-spy ${PYSPY:-none}, gdb ${GDB:-none}, sudo ${SUDO[*]:-no}"

# seconds of a time of ps (etime: [[dd-]hh:]mm:ss)
seconds() {
  local value=$1 days=0 h=0 m=0 s=0
  case "$value" in *-*) days=${value%%-*}; value=${value#*-} ;; esac
  IFS=: read -r a b c <<< "$value"
  if [ -n "$c" ]; then h=$a; m=$b; s=$c; else m=$a; s=$b; fi
  echo $(( 10#$days * 86400 + 10#$h * 3600 + 10#$m * 60 + 10#$s ))
}

# the name of the test of a command (as ctest: py_<module>[_<method>]), or of
# the executable
testName() {
  local command=$1 target
  target=$(sed -nE "s/.*runUnitTest\(\[[^]]*\], *'([^']+)'\).*/\1/p" <<< "$command")
  if [ -n "$target" ]; then
    IFS=. read -r module _ method <<< "$target"
    echo "py_${module}${method:+_$method}"
  else
    basename "${command%% *}"
  fi
}

# the state of each process: files (macOS: bash 3.2, no associative arrays)
STATE="$STACKS/.state"
mkdir -p "$STATE"
while kill -0 "$PARENT" 2>/dev/null; do
  while read -r pid etime command; do
    # the processes of the build tree: the application (not its launcher,
    # outside bin/) and the C++ tests
    case "$command" in "$BUILD"/Slicer-build/bin/*) ;; *) continue ;; esac
    elapsed=$(seconds "$etime")
    [ "$elapsed" -ge "$STACK_AFTER" ] || continue
    name=$(testName "$command")
    file="$STACKS/$name.txt"
    [ -f "$file" ] || printf '%s\n%s\n' "== $name (pid $pid)" "$command" > "$file"
    now=$(date +%s)
    last=$(cat "$STATE/$pid.last" 2>/dev/null || echo 0)
    if [ -n "$PYSPY" ] && [ $(( now - last )) -ge "$STACK_EVERY" ]; then
      echo "$now" > "$STATE/$pid.last"
      {
        echo
        echo "---- $(date -u +%H:%M:%S) after ${elapsed}s: Python stacks (py-spy)"
        "${SUDO[@]}" "$PYSPY" dump --pid "$pid" 2>&1 | head -400
      } >> "$file"
    fi
    if [ "$elapsed" -ge "$NATIVE_AFTER" ] && [ ! -f "$STATE/$pid.native" ]; then
      touch "$STATE/$pid.native"
      native="$STACKS/$name-native-$pid.txt"
      echo "== $name (pid $pid) after ${elapsed}s: native stacks" > "$native"
      case "$(uname -s)" in
        Darwin*) sample "$pid" 3 -mayDie >> "$native" 2>&1 || true ;;
        Linux*)
          if [ -n "$GDB" ]; then
            "${SUDO[@]}" "$GDB" -p "$pid" -batch -ex "set pagination off" -ex "thread apply all bt 40" >> "$native" 2>&1 || true
          fi ;;
      esac
      log "native stacks of $name ($pid) after ${elapsed}s"
    fi
  done < <(ps -A -o pid= -o etime= -o command= 2>/dev/null | sed -E 's/^ *//')
  sleep "$INTERVAL"
done
rm -rf "$STATE"
log "watchdog: end"
