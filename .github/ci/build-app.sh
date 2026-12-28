#!/bin/bash
# Build SlicerAstroApp (Release superbuild: 3D Slicer, its dependencies and the
# bundled extensions), package it and run the smoke test of the package.
#
#   build-app.sh <SlicerAstroApp source dir> <work dir>
#
# Environment:
#   Qt6_DIR             Qt 6 CMake directory (required)
#   JOBS                parallel jobs (default: number of processors)
#   BUILD_TIME_LIMIT    time limit of the build in minutes (default: none): the
#                       script stops (exit code 124) and the compiler cache keeps
#                       what was built for the next run
#   CMAKE_GENERATOR     e.g. Ninja (default: the CMake default)
#   EXTRA_CMAKE_ARGS    more arguments of the configuration (e.g. macOS target)
#   SMOKE_TEST          OFF: no smoke test of the package
#   RELEASE_TAG         vX.Y.Z or vX.Y.Z-YYYY-MM-DD: the packages of that release
#                       (default: the tag of GitHub Actions, if the ref is a tag)
#   TESTS               ON: the tests built too (BUILD_TESTING; test-app.sh
#                       runs those of SlicerAstro), default OFF. The workflow
#                       builds them in every run, the releases included: the
#                       same packages whether they come from the CI or not
#
# ccache is used if installed (CCACHE_DIR, CCACHE_MAXSIZE).
set -euo pipefail

SOURCE=$(cd "$1" && pwd)
WORK=$(mkdir -p "$2" && cd "$2" && pwd)
JOBS=${JOBS:-$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 4)}
if [ -z "${Qt6_DIR:-}" ]; then
  echo "Qt6_DIR must be set" >&2
  exit 1
fi
notice() { [ -n "${GITHUB_ACTIONS:-}" ] && echo "::notice title=$1::$2" || echo "== $1: $2"; }

if command -v ccache > /dev/null; then
  export CMAKE_C_COMPILER_LAUNCHER=ccache CMAKE_CXX_COMPILER_LAUNCHER=ccache
  export CCACHE_BASEDIR="$WORK" CCACHE_COMPRESS=1 CCACHE_SLOPPINESS=time_macros,include_file_mtime
  # zstd level 6, not 1: 13% smaller for the objects of C++ libraries (Qt),
  # for twice the time of level 1, negligible beside the compiler; the cache
  # of every platform within the 10 GB of GitHub (the results of an older
  # level recompressed after the build)
  export CCACHE_COMPRESSLEVEL=6
  echo "== ccache before the build: $(ccache --show-stats 2>/dev/null | grep -iE 'files in cache|cache size|Files:|Cache size' | tr -s ' \n' ' ')"
  ccache --zero-stats > /dev/null
  # The compiler of a result: its version, not the time of its file (the
  # default compiler_check=mtime), which a new runner image changes with the
  # same compiler (Windows 20261213: Visual Studio 17.14.37930 with the same
  # MSVC 19.44.35230; Linux the same week): a whole build again otherwise.
  # The headers (C library, SDK) are still checked by ccache, file by file.
  if command -v cl.exe > /dev/null && [ -z "${CXX:-}" ]; then
    compilerId="$(cl.exe 2>&1 > /dev/null | head -1 | tr -d '\r') ${VCToolsVersion:-}"
  else
    compilerId="$("${CXX:-c++}" -dumpfullversion 2>/dev/null || "${CXX:-c++}" --version | head -1)"
    compilerId="$("${CXX:-c++}" -dumpmachine 2>/dev/null) $compilerId"
  fi
  export CCACHE_COMPILERCHECK="string:${compilerId}"
  echo "== ccache compiler_check: $CCACHE_COMPILERCHECK"
  # what was compared before (compiler_check=mtime: the size and the time of
  # the compiler), to explain a cache that is not used
  for compiler in "${CC:-cc}" "${CXX:-c++}"; do
    path=$(command -v "$compiler" 2>/dev/null) || continue
    path=$(cd "$(dirname "$path")" && pwd -P)/$(basename "$path")
    real=$(perl -MCwd=realpath -e 'print realpath($ARGV[0])' "$path" 2>/dev/null || echo "$path")
    echo "== compiler $compiler: $real, $(perl -e '@s = stat($ARGV[0]); print "$s[7] bytes, mtime $s[9]"' "$real")"
  done
  # Linux: the compiler and the C library (headers in every compilation): a
  # new runner image with other headers misses the whole cache once
  if command -v dpkg-query > /dev/null; then
    echo "== packages: $(dpkg-query -W -f '${Package} ${Version}, ' libc6-dev gcc-11 g++-11 libstdc++-11-dev 2>/dev/null)"
  fi
  ccache --version | head -1
  ccache --show-config 2>/dev/null | grep -E '\((environment|.*ccache.conf)\)' || true
fi

if [ "$(uname)" = "Darwin" ]; then
  # Room in the Mach-O headers of every library (all the projects of the
  # superbuild read LDFLAGS) for the @rpath install names the packaging writes:
  # without it install_name_tool cannot rewrite the shorter names, e.g. the
  # bare "libPythonQt.dylib" loaded by the CTK libraries.
  export LDFLAGS="${LDFLAGS:+$LDFLAGS }-Wl,-headerpad_max_install_names"
fi

# Release tags (RELEASE_TAG, or the tag of GitHub Actions), as the releases of
# 3D Slicer:
# - vX.Y.Z: a Stable release, whose version has no date (packages
#   SlicerAstro-X.Y.Z-<platform>);
# - vX.Y.Z-YYYY-MM-DD: a Preview release, whose version keeps the date, the date
#   of the tag (packages SlicerAstro-X.Y.Z-YYYY-MM-DD-<platform>).
# X.Y.Z must be the version of the application; other v* tags stop the build.
# main: a Preview with the date of its commit (UTC), as the nightly Preview
# builds of 3D Slicer: the packages of the Preview release of that commit
# (release.sh tags vX.Y.Z-<date of the commit> and reuses them). The other
# branches and the pull requests: Experimental, with the date of the last
# commit.
RELEASE_TYPE=Experimental
RELEASE_ARGS=()
tag_date=
if [ -z "${RELEASE_TAG:-}" ] && [ "${GITHUB_REF_TYPE:-}" = tag ]; then
  RELEASE_TAG=$GITHUB_REF_NAME
fi
if [ -n "${RELEASE_TAG:-}" ]; then
  if [[ "$RELEASE_TAG" =~ ^v([0-9]+\.[0-9]+\.[0-9]+)(-([0-9]{4}-[0-9]{2}-[0-9]{2}))?$ ]]; then
    tag_version=${BASH_REMATCH[1]}
    tag_date=${BASH_REMATCH[3]}
  else
    echo "The tag $RELEASE_TAG is not a release tag: vX.Y.Z (stable) or vX.Y.Z-YYYY-MM-DD (preview)" >&2
    exit 1
  fi
  properties="$SOURCE/Applications/SlicerAstroApp/slicer-application-properties.cmake"
  version=$(for part in MAJOR MINOR PATCH; do
    sed -n "/^set(VERSION_$part\$/{n;s/[^0-9]//gp;}" "$properties"
  done | paste -s -d . -)
  if [ "$version" != "$tag_version" ]; then
    echo "The tag $RELEASE_TAG is not the version of the application ($version, $properties)" >&2
    exit 1
  fi
  if [ -z "$tag_date" ]; then
    RELEASE_TYPE=Stable
  else
    RELEASE_TYPE=Preview
    RELEASE_ARGS=(-DSlicer_MAIN_PROJECT_FORCED_WC_LAST_CHANGED_DATE:STRING="$tag_date")
  fi
elif [ "${GITHUB_REF:-}" = refs/heads/main ]; then
  # the same date as release.sh: the commit date of the commit, in UTC
  tag_date=$(TZ=UTC0 git -C "$SOURCE" log -1 --format=%cd --date=format-local:%Y-%m-%d HEAD)
  RELEASE_TYPE=Preview
  RELEASE_ARGS=(-DSlicer_MAIN_PROJECT_FORCED_WC_LAST_CHANGED_DATE:STRING="$tag_date")
fi
notice "Release type" "$RELEASE_TYPE${tag_date:+ ($tag_date)}${TESTS:+, tests built $TESTS}${RUN_TESTS:+, run $RUN_TESTS}"

# the processor of the runner: the times of the builds and of the tests
# compared between runs (the same work can take twice as long on another
# machine of the same runner image)
case "$(uname -s)" in
  Darwin*) cpu="$(sysctl -n machdep.cpu.brand_string 2>/dev/null), $(sysctl -n hw.ncpu 2>/dev/null) cores" ;;
  Linux*) cpu="$(sed -n 's/^model name[[:space:]]*: //p' /proc/cpuinfo | head -1), $(nproc) cores" ;;
  *) cpu="${PROCESSOR_IDENTIFIER:-unknown}, ${NUMBER_OF_PROCESSORS:-?} cores" ;;
esac
notice "Runner" "$cpu, $(uname -m)"

BUILD="$WORK/build"
start=$SECONDS
# A configuration or a build stopped by the network (GitHub not answering a
# git clone or a download for a few minutes: the superbuild, run 50409697824;
# the sources of Slicer cloned by the configuration, run 50549511103: "Could
# not resolve host: github.com" on the 3 attempts of git within seconds) is
# made again (up to 3 attempts, 2 min apart): it goes on where it stopped.
# file(DOWNLOAD) of CMake tells the failures of curl by their status: [6;"Couldn't
# resolve host name"] (the test data of Slicer, run 51130353226); 0 is a file
# that came with another hash, not the network. The check of https of Slicer
# (a small file of raw.githubusercontent.com) gives only their text ("HTTP
# response code said error", run 52315584282): known by its place.
network_error='SlicerCheckCMakeHTTPS\.cmake:[0-9]+|unable to access|Failed to clone|Could not resolve host|Failed to connect to|Connection timed out|Connection reset|early EOF|RPC failed|returned error: 5[0-9][0-9]|error: downloading|status: \[[1-9][0-9]*;'
configureLog="$WORK/configure-attempt.log"
for attempt in 1 2 3; do
  status=0
  # shellcheck disable=SC2086
  cmake -S "$SOURCE" -B "$BUILD" \
    -DCMAKE_BUILD_TYPE:STRING=Release \
    -DQt6_DIR:PATH="$Qt6_DIR" \
    -DBUILD_TESTING:BOOL="${TESTS:-OFF}" \
    -DSlicer_RELEASE_TYPE:STRING=$RELEASE_TYPE \
    ${RELEASE_ARGS[@]+"${RELEASE_ARGS[@]}"} \
    ${EXTRA_CMAKE_ARGS:-} 2>&1 | tee "$configureLog" || status=$?
  if [ "$status" -eq 0 ] || [ "$attempt" -eq 3 ] || ! grep -qE "$network_error" "$configureLog"; then
    break
  fi
  echo "::warning title=Configure::network error, attempt $attempt: configured again in 2 min ($(grep -m1 -E "$network_error" "$configureLog" | tr -d '\r' | cut -c1-200))"
  sleep 120
done
rm -f "$configureLog"
[ "$status" -eq 0 ] || exit "$status"

if [ -n "${BUILD_TIME_LIMIT:-}" ]; then
  # GNU timeout; on macOS (no coreutils) the perl version of this folder
  if TIMEOUT=$(command -v gtimeout || command -v timeout); then
    TIMEOUT=("$TIMEOUT")
  else
    TIMEOUT=(perl "$(cd "$(dirname "$0")" && pwd)/timeout.pl")
  fi
fi
# the build after a network error: within the time limit of the build
buildLog="$WORK/build-attempt.log"
for attempt in 1 2 3; do
  status=0
  if [ -n "${BUILD_TIME_LIMIT:-}" ]; then
    left=$(( BUILD_TIME_LIMIT * 60 - (SECONDS - start) ))
    if [ "$left" -le 0 ]; then
      status=124
      break
    fi
    "${TIMEOUT[@]}" --signal=TERM "${left}s" cmake --build "$BUILD" --config Release -j "$JOBS" 2>&1 \
      | tee "$buildLog" || status=$?
  else
    cmake --build "$BUILD" --config Release -j "$JOBS" 2>&1 | tee "$buildLog" || status=$?
  fi
  if [ "$status" -eq 0 ] || [ "$status" -eq 124 ] || [ "$attempt" -eq 3 ] \
     || ! grep -qE "$network_error" < <(tail -n 3000 "$buildLog"); then
    break
  fi
  echo "::warning title=Build::network error, attempt $attempt: built again in 2 min ($(grep -m1 -E "$network_error" < <(tail -n 3000 "$buildLog") | tr -d '\r' | cut -c1-200))"
  sleep 120
done
rm -f "$buildLog"
if [ "$status" -ne 0 ]; then
  [ "$status" -eq 124 ] && echo "== build stopped at the time limit (${BUILD_TIME_LIMIT} min): run again"
  exit "$status"
fi
notice "SlicerAstroApp" "built in $(( (SECONDS - start) / 60 )) min"
if command -v ccache > /dev/null; then
  notice "ccache" "$(ccache --print-stats 2>/dev/null | grep -E '^(direct_cache_hit|preprocessed_cache_hit|cache_miss|cache_size_kibibyte)' | tr '\t\n' '= ')"
  # The cache of the next run: only the results of this build. A result read
  # is touched by ccache (its time: the last use), so the results not used
  # since the start of this complete build are those of the older revisions of
  # the superbuild: removed, as the cache of every platform is kept by GitHub
  # within 10 GB for the whole repository (the least recently used caches are
  # evicted beyond it: a whole build again, 4 hours on macOS)
  ccache --evict-older-than "$(( SECONDS - start + 600 ))s" > /dev/null
  ccache --recompress "$CCACHE_COMPRESSLEVEL" > /dev/null
  notice "ccache" "results of this build kept: $(ccache --print-stats 2>/dev/null | grep -E '^(files_in_cache|cache_size_kibibyte)' | tr '\t\n' '= ')"
fi

# package (tar.gz on Linux, NSIS installer on Windows, DMG on macOS); on macOS
# the log of the hdiutil wrapper (Utilities/cpack-hdiutil.sh) is printed as it
# grows, so that it is in the job log even when the job runs out of time: CPack
# hides the output of hdiutil
export SLICERASTROAPP_HDIUTIL_LOG="$WORK/cpack-hdiutil.log"
: > "$SLICERASTROAPP_HDIUTIL_LOG"
tail_pid=
if [ "$(uname)" = Darwin ]; then
  tail -n +1 -f "$SLICERASTROAPP_HDIUTIL_LOG" &
  tail_pid=$!
fi
package_status=0
cmake --build "$BUILD/Slicer-build" --config Release --target package || package_status=$?
if [ -n "$tail_pid" ]; then
  sleep 1
  kill "$tail_pid" 2>/dev/null || true
fi
if [ -s "$SLICERASTROAPP_HDIUTIL_LOG" ]; then
  notice "DMG" "$(grep -E 'detach .*(done|failed)|time limit' "$SLICERASTROAPP_HDIUTIL_LOG" | tail -1)"
fi
if [ "$package_status" -ne 0 ]; then
  exit "$package_status"
fi
mkdir -p "$WORK/packages"
find "$BUILD/Slicer-build" -maxdepth 1 -type f \( -name 'SlicerAstro-*.tar.gz' -o -name 'SlicerAstro-*.exe' -o -name 'SlicerAstro-*.dmg' \) \
  -exec cp {} "$WORK/packages/" \;
ls -l "$WORK/packages"
notice "Package" "$(ls "$WORK/packages" | tr '\n' ' ')"

if [ "${SMOKE_TEST:-ON}" != "OFF" ]; then
  "$SOURCE/.github/ci/smoke-test.sh" "$WORK/packages" "$WORK/smoke"
fi
