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
#   $SLICERASTROAPP_HDIUTIL_LOG (the CI prints it as it grows), as CPack
#   hides them;
# - every command has a time limit: in the third run (2026-12-10) the job
#   of macos-15 arm64 stayed in the packaging for hours, until the time limit
#   of the job.
# - create -srcfolder: done here, as an empty image attached like above, the
#   folder copied with ditto, and the detach above. hdiutil itself attaches
#   its image browsable, so indexed and scanned, and then detaches it with no
#   retry: on the macos-15-intel runner (2026-12-20) it failed after 5
#   minutes with "create failed - Resource busy", the same busy volume as
#   the detach. With other options than the ones of CPack, hdiutil does it.
# The other commands run unchanged, with a time limit.

hdiutil=${SLICERASTROAPP_HDIUTIL:-/usr/bin/hdiutil}  # (another one for tests)
log=${SLICERASTROAPP_HDIUTIL_LOG:-${TMPDIR:-/tmp}/slicerastroapp-cpack-hdiutil.log}

note() {
  echo "cpack-hdiutil $(date '+%H:%M:%S') $*" >> "$log"
}

limit() {
  # limit <seconds> <command...>: the command is stopped (SIGALRM, status
  # 142) after <seconds>; perl is part of macOS, timeout is not
  seconds=$1
  shift
  perl -e 'alarm shift; exec @ARGV or exit 127' "$seconds" "$@"
}

limited() {
  # the status of a limited command, noted when it ran out of time
  if [ "$1" -eq 142 ]; then
    note "$2: stopped after the time limit"
  fi
  return "$1"
}

holders() {
  # the processes with files open on the volume (all users when sudo allows)
  note "processes using $1:"
  { limit 60 sudo -n lsof -nP 2>/dev/null || limit 60 lsof -nP 2>/dev/null; } | grep -F "$1" | head -20 >> "$log"
}

detach_volume() {
  # detach_volume "<volume>" [options]: retried, then forced, then diskutil
  volume=$1
  waited=0
  attempt=1
  while [ "$waited" -lt 300 ]; do
    if output=$(limit 120 "$hdiutil" detach "$@" 2>&1); then
      note "detach $volume: done (attempt $attempt, after ${waited} s)"
      return 0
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
  if limit 120 "$hdiutil" detach -force "$@" >> "$log" 2>&1; then
    note "detach $volume: done (forced)"
    return 0
  fi
  holders "$volume"
  note "detach $volume: unmounting with diskutil"
  limit 120 diskutil unmount force "$volume" >> "$log" 2>&1
  if limit 120 "$hdiutil" detach -force "$@" >> "$log" 2>&1 || ! mount | grep -qF " on $volume "; then
    note "detach $volume: done after diskutil"
    return 0
  fi
  note "detach $volume: failed"
  limit 60 "$hdiutil" info >> "$log" 2>&1
  return 1
}

create_from_folder() {
  # create [-ov] -srcfolder <folder> [-volname <name>] [-fs <fs>]
  # [-format UDRW] <image> (the call of CPack); status 64 for other options
  overwrite= srcfolder= volname= fs=HFS+ image=
  while [ $# -gt 0 ]; do
    case "$1" in
      -ov) overwrite=-ov; shift ;;
      -srcfolder|-volname|-fs|-format)
        [ $# -ge 2 ] || return 64
        case "$1" in
          -srcfolder) srcfolder=$2 ;;
          -volname) volname=$2 ;;
          -fs) fs=$2 ;;
          -format) [ "$2" = UDRW ] || return 64 ;;
        esac
        shift 2 ;;
      -*) return 64 ;;
      *) [ -z "$image" ] || return 64; image=$1; shift ;;
    esac
  done
  [ -n "$srcfolder" ] && [ -d "$srcfolder" ] && [ -n "$image" ] || return 64
  [ -n "$volname" ] || volname=$(basename "$srcfolder")

  # the size of the folder, with room for the file system (the free space
  # costs nothing: CPack compresses the image)
  kb=$(du -sk "$srcfolder" | cut -f 1)
  mb=$((kb * 12 / 10 / 1024 + 200))
  note "create $image: ${mb} MB for $kb KB of $srcfolder"
  limit 600 "$hdiutil" create $overwrite -size "${mb}m" -type UDIF \
    -fs "$fs" -volname "$volname" "$image" >> "$log" 2>&1
  limited $? create || return
  mountpoint=$(mktemp -d "${TMPDIR:-/tmp}/cpack-hdiutil.XXXXXX") || return
  note "create $image: attached at $mountpoint"
  limit 600 "$hdiutil" attach -nobrowse -noverify -noautoopen -mountpoint "$mountpoint" "$image" >> "$log" 2>&1
  limited $? attach || { rmdir "$mountpoint"; return 1; }
  { limit 60 mdutil -i off "$mountpoint" || limit 60 sudo -n mdutil -i off "$mountpoint"; } >> "$log" 2>&1 \
    || note "Spotlight could not be turned off on $mountpoint"
  limit 2400 ditto "$srcfolder" "$mountpoint" >> "$log" 2>&1
  limited $? ditto
  copied=$?
  [ "$copied" -eq 0 ] || note "create $image: the copy failed (status $copied)"
  detach_volume "$mountpoint" || return 1
  rmdir "$mountpoint" 2>/dev/null
  [ "$copied" -eq 0 ] || return 1
  note "create $image: done"
}

case "$1" in
  create)
    shift
    note "hdiutil create $*"
    create_from_folder "$@"
    status=$?
    if [ "$status" -eq 64 ]; then
      limit 2400 "$hdiutil" create "$@"
      limited $? create
      status=$?
    fi
    note "hdiutil create: status $status"
    exit "$status"
    ;;
  attach)
    shift
    note "hdiutil attach -nobrowse -noverify -noautoopen $*"
    output=$(limit 600 "$hdiutil" attach -nobrowse -noverify -noautoopen "$@" 2>&1)
    limited $? attach
    status=$?
    echo "$output"
    echo "$output" >> "$log"
    volume=$(echo "$output" | grep -o '/Volumes/.*' | head -1)
    if [ "$status" -eq 0 ] && [ -n "$volume" ]; then
      { limit 60 mdutil -i off "$volume" || limit 60 sudo -n mdutil -i off "$volume"; } >> "$log" 2>&1 \
        || note "Spotlight could not be turned off on $volume"
    fi
    exit "$status"
    ;;
  detach)
    shift
    ;;
  *)
    note "hdiutil $*"
    limit 2400 "$hdiutil" "$@"
    limited $? "$1"
    status=$?
    note "hdiutil $1: status $status"
    exit "$status"
    ;;
esac

detach_volume "$@"
