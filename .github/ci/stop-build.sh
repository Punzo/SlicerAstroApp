#!/bin/bash
# Stop what is left of the build of a cancelled job, before its compiler cache
# is saved. The cancellation stops the step, but the projects of the superbuild
# (ninja, cmake and the compilers under ccache) go on and write in the cache:
# the archive of the cache failed ("file changed as we read it", run
# 50484397282 macOS arm64) and the build of the cancelled run was lost.
# ccache writes a result to a temporary file renamed at the end: a ccache
# stopped leaves no result half written.
set -u

case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*)
    for name in ninja cmake ccache; do
      taskkill //F //T //IM "$name.exe" > /dev/null 2>&1 || true
    done
    sleep 2
    tasklist | grep -iE '^(ninja|cmake|ccache)\.exe' || echo "== build stopped"
    ;;
  *)
    pattern='ninja|cmake|make|ccache'
    for _ in $(seq 30); do
      pgrep -x "$pattern" > /dev/null || break
      pkill -KILL -x "$pattern" || true
      sleep 1
    done
    pgrep -lx "$pattern" || echo "== build stopped"
    ;;
esac
exit 0
