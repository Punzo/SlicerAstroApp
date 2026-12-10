#!/bin/sh
#
# hdiutil for the DMG of CPack (CPACK_COMMAND_HDIUTIL), in place of the
# wrapper of 3D Slicer (CMake/SlicerCPackHdiutil.sh: detach retried for about
# a minute, then forced). On the macos-15 arm64 runners of GitHub the
# temporary disk image stayed busy: the detach failed, even forced, in two
# runs in a row (2026-12-10), with a diskimages-helper still running at the
# end of the job. So:
# - attach: the volume is not browsable and not verified, and Spotlight is
#   turned off on it (no indexing of the ~860 binaries of the application);
# - detach: retried for about 5 minutes, then forced, then unmounted with
#   diskutil;
# - every call, its output and the processes that hold the volume go to
#   $SLICERASTROAPP_HDIUTIL_LOG (the CI prints it), as CPack hides them.
# The other commands run unchanged.

hdiutil=${SLICERASTROAPP_HDIUTIL:-/usr/bin/hdiutil}  # (another one for tests)
log=${SLICERASTROAPP_HDIUTIL_LOG:-${TMPDIR:-/tmp}/slicerastroapp-cpack-hdiutil.log}

note() {
  echo "$(date '+%H:%M:%S') $*" >> "$log"
}

holders() {
  # the processes with files open on the volume (all users when sudo allows)
  note "processes using $1:"
  { sudo -n lsof -nP 2>/dev/null || lsof -nP 2>/dev/null; } | grep -F "$1" | head -20 >> "$log"
}

case "$1" in
  attach)
    shift
    note "hdiutil attach -nobrowse -noverify -noautoopen $*"
    output=$("$hdiutil" attach -nobrowse -noverify -noautoopen "$@" 2>&1)
    status=$?
    echo "$output"
    echo "$output" >> "$log"
    volume=$(echo "$output" | grep -o '/Volumes/.*' | head -1)
    if [ "$status" -eq 0 ] && [ -n "$volume" ]; then
      { mdutil -i off "$volume" || sudo -n mdutil -i off "$volume"; } >> "$log" 2>&1 \
        || note "Spotlight could not be turned off on $volume"
    fi
    exit "$status"
    ;;
  detach)
    shift
    ;;
  *)
    note "hdiutil $*"
    exec "$hdiutil" "$@"
    ;;
esac

# detach "<volume>"
volume=$1
waited=0
attempt=1
while [ "$waited" -lt 300 ]; do
  if output=$("$hdiutil" detach "$@" 2>&1); then
    note "detach $volume: done (attempt $attempt, after ${waited} s)"
    exit 0
  fi
  note "detach $volume: attempt $attempt failed: $output"
  if [ "$attempt" -eq 1 ] || [ $((attempt % 6)) -eq 0 ]; then
    holders "$volume"
  fi
  sleep 10
  waited=$((waited + 10))
  attempt=$((attempt + 1))
done

note "detach $volume: forcing"
if "$hdiutil" detach -force "$@" >> "$log" 2>&1; then
  exit 0
fi
holders "$volume"
note "detach $volume: unmounting with diskutil"
diskutil unmount force "$volume" >> "$log" 2>&1
if "$hdiutil" detach -force "$@" >> "$log" 2>&1 || [ ! -d "$volume" ]; then
  note "detach $volume: done after diskutil"
  exit 0
fi
note "detach $volume: failed"
"$hdiutil" info >> "$log" 2>&1
exit 1
