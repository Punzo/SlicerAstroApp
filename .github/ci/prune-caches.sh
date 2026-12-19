#!/bin/bash
# The compiler caches of the repository within the quota of GitHub: 10 GB for
# all the caches of a repository, beyond which GitHub evicts the least
# recently used ones, whatever their platform. The older caches of Linux and
# Windows, kept until the end of the run (the macOS jobs, hours later), made
# it evict the newest arm64 cache (run 50487521401: its whole build again,
# 4 hours).
#
#   prune-caches.sh room <key prefix> <cache dir>
#     before the cache of this run is saved: the older caches of the platform
#     deleted now if the quota has no room for the new one (CACHE_LIMIT_GB,
#     default 10), as the new one replaces them
#   prune-caches.sh older <key prefix> <key of this run>
#     once the cache of this run is saved: the older caches of the platform
#     deleted (kept if it is not saved: they are the ones to keep then)
#
# Environment: GH_TOKEN (actions: write), GH_REPO, GITHUB_REF.
# Never fails the job: a cache not deleted is evicted by GitHub in the end.
set -uo pipefail

mode=$1
prefix=$2
ref=${GITHUB_REF:?}
warning() { echo "::warning title=Compiler cache::$1"; }

# the caches of the platform and ref, the newest first: id key size
list() {
  gh cache list --ref "$ref" --key "$prefix" --sort created_at --order desc \
    --limit 100 --json id,key,sizeInBytes --jq '.[] | "\(.id) \(.key) \(.sizeInBytes)"'
}

delete() {  # lines "id key size"
  local id name size
  while read -r id name size; do
    [ -n "$id" ] || continue
    if gh cache delete "$id"; then
      echo "deleted $name ($(( size / 1048576 )) MiB)"
    else
      warning "$name not deleted"
    fi
  done
}

case "$mode" in
  room)
    dir=$3
    limit=$(( ${CACHE_LIMIT_GB:-10} * 1000000000 ))
    # the size of the new cache: its files (already compressed by ccache, the
    # archive of the cache is not smaller)
    new=$(du -sk "$dir" 2> /dev/null | cut -f1)
    new=$(( ${new:-0} * 1024 ))
    if ! total=$(gh cache list --limit 1000 --json sizeInBytes --jq 'map(.sizeInBytes) | add // 0'); then
      warning "the caches not listed: no room made for the cache of this run"
      exit 0
    fi
    echo "caches of the repository: $(( total / 1048576 )) MiB, this one: $(( new / 1048576 )) MiB, quota: $(( limit / 1048576 )) MiB"
    if [ $(( total + new )) -le "$limit" ]; then
      exit 0
    fi
    if ! caches=$(list); then
      warning "the caches of $prefix not listed: no room made for the cache of this run"
      exit 0
    fi
    echo "no room: the older caches of $prefix deleted before this one is saved"
    delete <<< "$caches"
    ;;
  older)
    key=$3
    if ! caches=$(list); then
      warning "the caches of $prefix not listed: the older ones not deleted"
      exit 0
    fi
    echo "$caches"
    # actions/cache/save only warns when the cache is not saved (e.g. a file
    # of the cache written while it is archived)
    if ! awk -v key="$key" '$2 == key {found = 1} END {exit !found}' <<< "$caches"; then
      warning "$key not saved: the older caches of $prefix kept"
      exit 0
    fi
    # the caches created before this one (one saved since, by a newer run, is
    # the newest: kept)
    delete < <(awk -v key="$key" '$2 == key {found = 1; next} found {print $1, $2, $3}' <<< "$caches")
    ;;
  *)
    echo "usage: $0 room|older <key prefix> <cache dir|key>" >&2
    exit 2
    ;;
esac
exit 0
