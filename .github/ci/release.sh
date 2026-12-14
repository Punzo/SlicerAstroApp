#!/bin/bash
# The Release workflow (release.yml), by hand: Actions > Release > Run workflow,
# or gh workflow run release.yml -R Punzo/SlicerAstroApp
#
#   ci: the CI of the head of main must pass: the SlicerAstroApp workflow of the
#       commit (started if it has no run, once the runs of main going on end;
#       the failed jobs run again, up to 3 attempts, as when a first build stops
#       at the time limit) and the Extension (Linux) workflow of the SlicerAstro
#       commit of CMakeLists.txt (read only: the run must exist and pass);
#   cd: then the tag on that commit: vX.Y.Z-YYYY-MM-DD for a Preview (the
#       version of the application, the date of the day, UTC), vX.Y.Z for a
#       Stable release; and the SlicerAstroApp workflow of the tag: the
#       packages and the release.
# A job of GitHub stops after 6 hours: before that, the workflow starts itself
# again, with the input "resume" saying where it was, at most 8 times.
#
#   release.sh <stable: true|false> [<resume: "<stage: ci|cd> <commit> <tag, or -> <run>">]
set -euo pipefail
stable=${1:-false}
repo=$GITHUB_REPOSITORY
fail() { echo "::error title=Release::$1"; exit 1; }
read -r stage sha tag hop extra <<< "${2:-}"
if [ -z "$stage" ]; then
  stage=ci sha= tag= hop=1
else
  [[ "$stage" =~ ^(ci|cd)$ && "$sha" =~ ^[0-9a-f]{40}$ && -n "$tag" && "$hop" =~ ^[0-9]+$ && -z "$extra" ]] \
    || fail "resume is \"<ci|cd> <commit> <tag, or -> <run>\" (empty when started by hand): ${2:-}"
  [ "$tag" != - ] || tag=
  [ "$stage" = ci ] || [ -n "$tag" ] || fail "resume: the cd stage needs the tag"
fi
deadline=$(( $(date +%s) + 330 * 60 ))
notice() { echo "::notice title=$1::$2"; echo "$1: $2"; }

next_hop() {
  [ "$hop" -lt 8 ] || fail "still waiting after $hop jobs: the release stops"
  gh workflow run release.yml -R "$repo" --ref main \
    -f stable="$stable" -f resume="$stage $sha ${tag:--} $(( hop + 1 ))"
  notice "Release" "6 hours: the workflow goes on in a new run ($stage, $sha${tag:+, $tag})"
  exit 0
}

# the last run of a workflow of a commit: "<id> <attempt> <status> <conclusion>"
last_run() { # <repo> <workflow file> <commit> [<branch or tag>]
  gh api "repos/$1/actions/workflows/$2/runs?head_sha=$3&per_page=20" \
    --jq "[.workflow_runs[] | select(\"${4:-}\" == \"\" or .head_branch == \"${4:-}\")][0]
          | select(.) | \"\(.id) \(.run_attempt) \(.status) \(.conclusion)\""
}

# starts the run of the commit when it has none, once the runs of the branch
# going on end (a new run of the branch stops them: their compiler caches
# would be lost)
start_run() { # <label> <workflow file> <commit> <branch or tag>
  local label=$1 wf=$2 commit=$3 ref=$4 busy
  while [ -z "$(last_run "$repo" "$wf" "$commit" "$ref")" ]; do
    busy=$(gh api "repos/$repo/actions/workflows/$wf/runs?branch=$ref&per_page=20" \
      --jq '[.workflow_runs[] | select(.status != "completed")] | length')
    if [ "$busy" = 0 ]; then
      # a run of a branch builds its head: the commit must still be it
      head=$(gh api "repos/$repo/commits/$ref" --jq .sha)
      [ "$head" = "$commit" ] || fail "$label: $ref is now at $head, not $commit: start the release again"
      gh workflow run "$wf" -R "$repo" --ref "$ref"
      notice "$label" "started ($wf, $ref)"
      # the new run, listed in a few seconds (never a second one)
      for _ in $(seq 20); do
        sleep 30
        [ -z "$(last_run "$repo" "$wf" "$commit" "$ref")" ] || return 0
      done
      fail "$label: the run started for $commit is not listed"
    else
      [ "$(date +%s)" -lt "$deadline" ] || next_hop
      sleep 300
    fi
  done
}

# waits for the run of the commit; the failed jobs run again up to 3 attempts
wait_run() { # <label> <repo> <workflow file> <commit> <branch or tag> <rerun: yes|no>
  local label=$1 r=$2 wf=$3 commit=$4 ref=$5 rerun=$6 run
  while true; do
    run=$(last_run "$r" "$wf" "$commit" "$ref")
    [ -n "$run" ] || fail "$label: no run of $r $wf for $commit"
    read -r id attempt status conclusion <<< "$run"
    if [ "$status" = completed ]; then
      case $conclusion in
        success) notice "$label" "passed: https://github.com/$r/actions/runs/$id"; return 0 ;;
        failure|timed_out)
          if [ "$rerun" = yes ] && [ "$attempt" -lt 3 ]; then
            gh run rerun "$id" -R "$r" --failed
            notice "$label" "attempt $attempt failed: the failed jobs run again"
            sleep 60
            continue
          fi ;;
      esac
      fail "$label: $conclusion (attempt $attempt): https://github.com/$r/actions/runs/$id"
    fi
    [ "$(date +%s)" -lt "$deadline" ] || next_hop
    sleep 300
  done
}

if [ -z "$sha" ]; then
  sha=$(gh api "repos/$repo/commits/main" --jq .sha)
fi
git fetch -q origin "$sha"
astro=$(git show "$sha:CMakeLists.txt" | sed -n '/^slicerastroapp_add_extension(SlicerAstro$/{n;s/^ *\([^ ]*\) \([0-9a-f]\{40\}\).*/\1 \2/p;}')
read -r astro_repo astro_sha _ <<< "$astro"
[ -n "$astro_sha" ] || fail "no SlicerAstro commit in CMakeLists.txt"

if [ "$stage" = ci ]; then
  notice "Release" "CI of $sha (SlicerAstro $astro_repo $astro_sha)"
  start_run "SlicerAstroApp CI" app.yml "$sha" main
  wait_run "SlicerAstro CI" "$astro_repo" extension.yml "$astro_sha" "" no
  wait_run "SlicerAstroApp CI" "$repo" app.yml "$sha" main yes

  properties=Applications/SlicerAstroApp/slicer-application-properties.cmake
  version=$(for part in MAJOR MINOR PATCH; do
    git show "$sha:$properties" | sed -n "/^set(VERSION_$part\$/{n;s/[^0-9]//gp;}"
  done | paste -s -d . -)
  if [ "$stable" = true ]; then
    tag=v$version
    message="SlicerAstro $version"
  else
    tag=v$version-$(date -u +%F)
    message="SlicerAstro $version Preview (${tag#v$version-})"
  fi
  if git ls-remote --exit-code --tags origin "refs/tags/$tag" > /dev/null; then
    fail "the tag $tag exists already"
  fi
  # an annotated tag, as by hand (BUILD.md)
  object=$(gh api "repos/$repo/git/tags" -f tag="$tag" -f object="$sha" -f type=commit \
    -f message="$message" --jq .sha)
  gh api "repos/$repo/git/refs" -f ref="refs/tags/$tag" -f sha="$object" > /dev/null
  notice "Release" "tag $tag on $sha"
  stage=cd
fi

start_run "SlicerAstroApp CD" app.yml "$sha" "$tag"
wait_run "SlicerAstroApp CD" "$repo" app.yml "$sha" "$tag" yes
notice "Release" "$tag released: https://github.com/$repo/releases/tag/$tag"
