#!/bin/bash
# The packages of a release tag taken from the CI run of its commit (the job
# packages of app.yml, in the run of a v* tag): for each platform, the package
# of that run is reused when its job passed the tests of the package
# (tested-packages.sh) and the package has the version of the tag
# (SlicerAstro-<version>-<platform>); the other platforms are built by the run
# of the tag (without the tests of SlicerAstro).
#
#   reuse-packages.sh <download dir>
#
# Environment: GH_TOKEN, GITHUB_REPOSITORY, GITHUB_SHA, GITHUB_REF_NAME (the
# tag), RUN (the run to take the packages from; empty: the newest run of a push
# to main of the commit), GITHUB_OUTPUT (the outputs: linux and windows,
# true when reused; macos, the matrix of the macOS packages to build).
# The packages reused are in <download dir>/<platform>/.
set -uo pipefail
DEST=$1
repo=$GITHUB_REPOSITORY
version=${GITHUB_REF_NAME#v}
output() { echo "$1=$2" >> "${GITHUB_OUTPUT:-/dev/stdout}"; }
note() { echo "::notice title=Packages::$*"; }

run=${RUN:-}
if [ -z "$run" ]; then
  run=$(gh api "repos/$repo/actions/workflows/app.yml/runs?head_sha=$GITHUB_SHA&event=push&branch=main&per_page=20" \
    --jq '.workflow_runs[0].id // empty' 2>/dev/null || true)
  [ -n "$run" ] || note "no CI run of main for $GITHUB_SHA: every platform is built"
fi
if [ -n "$run" ]; then
  head=$(gh api "repos/$repo/actions/runs/$run" --jq .head_sha 2>/dev/null || true)
  if [ "$head" != "$GITHUB_SHA" ]; then
    note "run $run builds ${head:-?}, not $GITHUB_SHA: every platform is built"
    run=
  fi
fi

# the platforms whose package passed its tests (the others: why, in the log)
tested=
if [ -n "$run" ]; then
  tested=$("$(dirname "$0")/tested-packages.sh" "$run" || true)
fi

reused=() built=() macos=()
for platform in linux windows macos-arm64 macos-x86_64; do
  ok=false
  if [ -n "$run" ]; then
    if ! grep -qx "$platform" <<< "$tested"; then
      note "$platform: the package of run $run did not pass its tests: built again"
    elif ! gh run download "$run" -R "$repo" -n "SlicerAstro-$platform" -D "$DEST/$platform" > /dev/null 2>&1; then
      note "$platform: no package in run $run (expired?): built again"
    elif ! ls "$DEST/$platform" | grep -qE "^SlicerAstro-${version//./\\.}-(linux|win|macosx)-"; then
      note "$platform: the packages of run $run are not those of $version ($(ls "$DEST/$platform" | tr '\n' ' ')): built again"
    else
      ok=true
    fi
  fi
  if [ "$ok" = true ]; then
    reused+=("$platform")
    ls -l "$DEST/$platform"
  else
    rm -rf "${DEST:?}/$platform"
    built+=("$platform")
    case $platform in
      macos-arm64) macos+=('{"runner":"macos-15","arch":"arm64"}') ;;
      macos-x86_64) macos+=('{"runner":"macos-15-intel","arch":"x86_64"}') ;;
    esac
  fi
done

[[ " ${reused[*]} " == *" linux "* ]] && output linux true || output linux false
[[ " ${reused[*]} " == *" windows "* ]] && output windows true || output windows false
output macos "[$(IFS=,; echo "${macos[*]}")]"
note "${run:+run $run: }reused: ${reused[*]:-none}; built: ${built[*]:-none}"
exit 0
