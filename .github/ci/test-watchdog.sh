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
#     (when installed): <work dir>/stacks/<test>-native-<pid>.txt;
#   - macOS: a native profile (sample, 5 seconds) once at PROFILE_AFTER
#     seconds (default 120), where the slow tests spend their time (the
#     rendering of the virtual machines): <work dir>/stacks/<test>-profile-<pid>.txt.
# Windows: the native stacks only, with cdb (the debugger of the Windows SDK of
# the runners): of the first test over STACK_AFTER seconds (in every run: that
# they can be read) and of each test at NATIVE_AFTER seconds (there default
# 300: the longest tests take 80 seconds). No symbols: the library and the
# nearest exported function of each frame. On every platform, the logs of the
# application are copied every WATCHDOG_INTERVAL seconds (copy-app-logs.sh).
# py-spy is installed in a virtual environment next to the work dir (pip);
# without it, only the native stacks.
set -uo pipefail
BUILD=$(cd "$1" && pwd)
WORK=$2
PARENT=$3
INTERVAL=${WATCHDOG_INTERVAL:-20}
STACK_AFTER=${STACK_AFTER:-60}
STACK_EVERY=${STACK_EVERY:-60}
case "$(uname -s)" in
  Linux*|Darwin*) NATIVE_AFTER=${NATIVE_AFTER:-780} ;;
  *) NATIVE_AFTER=${NATIVE_AFTER:-300} ;;
esac
PROFILE_AFTER=${PROFILE_AFTER:-120}
STACKS="$WORK/stacks"
mkdir -p "$STACKS"
log() { echo "$(date -u +%H:%M:%S) $*" >> "$STACKS/watchdog.log"; }

# the name of the test of a command (as ctest: py_<module>[_<method>]), or of
# the executable
testName() {
  local command=$1 target
  # slicer.testing.runUnitTest, or SlicerAstroUnitTest.run (SlicerAstro's
  # runner of the Python tests): ([<dirs>], '<module>[.<class>.<method>]')
  target=$(sed -nE "s/.*(runUnitTest|SlicerAstroUnitTest\.run)\(\[[^]]*\], *'([^']+)'\).*/\2/p" <<< "$command")
  if [ -n "$target" ]; then
    IFS=. read -r module _ method <<< "$target"
    echo "py_${module}${method:+_$method}"
  else
    basename "${command%% *}"
  fi
}

# the logs of the application, copied while the tests run (it deletes its
# older logs): every platform
CI_DIR="$(cd "$(dirname "$0")" && pwd)"
copyLogs() { "$CI_DIR/copy-app-logs.sh" "$BUILD" "$WORK" 2>> "$STACKS/watchdog.log" || true; }
case "$(uname -s)" in
  Linux*|Darwin*) ;;
  *)
    CDB=$(command -v cdb || true)
    for folder in "/c/Program Files (x86)/Windows Kits/10/Debuggers/x64" "/c/Program Files/Windows Kits/10/Debuggers/x64"; do
      if [ -z "$CDB" ] && [ -x "$folder/cdb.exe" ]; then CDB="$folder/cdb.exe"; fi
    done
    log "watchdog on $(uname -s): cdb ${CDB:-none (the logs of the application only)}"
    # <pid> <seconds> <command> of the processes of the build tree
    WATCHDOG_BIN="$(cygpath -w "$BUILD")\\Slicer-build\\bin\\"
    export WATCHDOG_BIN
    # shellcheck disable=SC2016
    processes='Get-CimInstance Win32_Process |
      Where-Object { $_.ExecutablePath -and $_.ExecutablePath.StartsWith($env:WATCHDOG_BIN, "OrdinalIgnoreCase") } |
      ForEach-Object { "{0} {1} {2}" -f $_.ProcessId, [int]((Get-Date) - $_.CreationDate).TotalSeconds, $_.CommandLine }'
    checked=0 dumped=" "
    while kill -0 "$PARENT" 2>/dev/null; do
      copyLogs
      while [ -n "$CDB" ] && read -r pid elapsed command; do
        if [ "$elapsed" -ge "$NATIVE_AFTER" ]; then
          case "$dumped" in *" $pid "*) continue ;; esac
          dumped="$dumped$pid "
        elif [ "$elapsed" -ge "$STACK_AFTER" ] && [ "$checked" -eq 0 ]; then
          :
        else
          continue
        fi
        checked=1
        # (no quotes nor backslashes in the names of the files)
        name=$(testName "$(tr -d '"' <<< "$command" | tr '\\' /)")
        native="$STACKS/$name-native-$pid-${elapsed}s.txt"
        printf '%s\n%s\n' "== $name (pid $pid) after ${elapsed}s: native stacks" "$command" > "$native"
        # -pv: only suspended while it is read, not debugged
        timeout 120 "$CDB" -pv -p "$pid" -c "~*kn 60; qd" < /dev/null >> "$native" 2>&1 || true
        log "native stacks of $name ($pid) after ${elapsed}s: $(wc -l < "$native") lines"
      done < <(powershell -NoProfile -NonInteractive -Command "$processes" 2>> "$STACKS/watchdog.log" | tr -d '\r')
      sleep "$INTERVAL"
    done
    log "watchdog: end"
    exit 0 ;;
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

# the state of each process: files (macOS: bash 3.2, no associative arrays)
STATE="$STACKS/.state"
mkdir -p "$STATE"
while kill -0 "$PARENT" 2>/dev/null; do
  copyLogs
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
    if [ "$(uname -s)" = Darwin ] && [ "$elapsed" -ge "$PROFILE_AFTER" ] && [ "$elapsed" -lt "$NATIVE_AFTER" ] \
      && [ ! -f "$STATE/$pid.profile" ]; then
      touch "$STATE/$pid.profile"
      profile="$STACKS/$name-profile-$pid.txt"
      echo "== $name (pid $pid) after ${elapsed}s: native profile (5 s)" > "$profile"
      sample "$pid" 5 -mayDie >> "$profile" 2>&1 || true
      log "native profile of $name ($pid) after ${elapsed}s"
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
  done < <(ps -A -ww -o pid= -o etime= -o command= 2>/dev/null | sed -E 's/^ *//')
  sleep "$INTERVAL"
done
rm -rf "$STATE"
log "watchdog: end"
