#!/bin/bash
# The Release workflow (release.yml), by hand: Actions > Release > Run workflow,
# or gh workflow run release.yml -R Punzo/SlicerAstroApp
#
#   the tag: vX.Y.Z-YYYY-MM-DD for a Preview (the version of the application,
#       the date of the commit, UTC: the version of the packages of the CI of
#       main, Preview too), vX.Y.Z for a Stable release; the release stops at
#       once if the tag exists;
#   ci: the packages of the head of main. A Preview: the run of the
#       SlicerAstroApp workflow of the push of that commit to main, waited for
#       (not run again: it runs the tests). A Stable release, or no such run:
#       the SlicerAstroApp workflow on the head of main, started with the
#       input release=<tag>: the packages of that release, no tests (the
#       failed jobs run again, up to 3 attempts, as when a first build stops
#       at the time limit). And the Extension (Linux) workflow of the
#       SlicerAstro commit of CMakeLists.txt (read only: the run must exist
#       and pass). A platform that fails does not stop the release: CD builds
#       it;
#   cd: then the tag on that commit and the SlicerAstroApp workflow of the
#       tag, with the input packages_run=<the run of the ci>: the package of
#       each platform of the ci that passed its smoke test, and the release;
#       the others built again (no tests).
# A job of GitHub stops after 6 hours: before that, the workflow starts itself
# again, with the input "resume" saying where it was, at most 8 times.
#
#   release.sh <stable: true|false> [<resume: "<stage: ci|cd> <commit> <tag> <hop> <run>">]
set -euo pipefail
stable=${1:-false}
repo=$GITHUB_REPOSITORY
# (on the standard error: also from inside $(...))
fail() { echo "::error title=Release::$1" >&2; exit 1; }
notice() { echo "::notice title=$1::$2"; echo "$1: $2"; }
read -r stage sha tag hop run extra <<< "${2:-}"
if [ -z "$stage" ]; then
  stage=start sha= tag= hop=1 run=
else
  [[ "$stage" =~ ^(ci|cd)$ && "$sha" =~ ^[0-9a-f]{40}$ && "$tag" =~ ^v[0-9] && "$hop" =~ ^[0-9]+$
     && "$run" =~ ^[0-9]+$ && -z "$extra" ]] \
    || fail "resume is \"<ci|cd> <commit> <tag> <hop> <run>\" (empty when started by hand): ${2:-}"
fi
deadline=$(( $(date +%s) + 330 * 60 ))

next_hop() {
  [ "$hop" -lt 8 ] || fail "still waiting after $hop jobs: the release stops"
  gh workflow run release.yml -R "$repo" --ref main \
    -f stable="$stable" -f resume="$stage $sha $tag $(( hop + 1 )) $run"
  notice "Release" "6 hours: the workflow goes on in a new run ($stage, $sha, $tag, run $run)"
  exit 0
}

# starts the SlicerAstroApp workflow on <ref> (the head of main, or a tag) and
# prints the id of the new run, which must build <commit>
start_run() { # <label> <ref> <commit> <inputs: -f name=value ...>
  local label=$1 ref=$2 commit=$3 since id head
  shift 3
  since=$(date -u -d '-2 min' +%FT%TZ)
  gh workflow run app.yml -R "$repo" --ref "$ref" "$@" >&2
  for _ in $(seq 20); do
    sleep 15
    read -r id head <<< "$(gh api "repos/$repo/actions/workflows/app.yml/runs?event=workflow_dispatch&branch=$ref&per_page=10" \
      --jq "[.workflow_runs[] | select(.created_at >= \"$since\")][-1] | select(.) | \"\(.id) \(.head_sha)\"")"
    if [ -n "$id" ]; then
      [ "$head" = "$commit" ] || fail "$label: run $id builds $head, not $commit ($ref moved): start the release again"
      notice "$label" "started: https://github.com/$repo/actions/runs/$id" >&2
      echo "$id"
      return 0
    fi
  done
  fail "$label: the run started on $ref is not listed"
}

# waits for a run; the failed jobs run again up to 3 attempts
wait_run() { # <label> <repo> <run> <rerun: yes|no> <allow-failure: yes|no>
  local label=$1 r=$2 id=$3 rerun=$4 allow_failure=${5:-no} attempt status conclusion
  while true; do
    read -r attempt status conclusion <<< "$(gh api "repos/$r/actions/runs/$id" \
      --jq '"\(.run_attempt) \(.status) \(.conclusion)"')"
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
      if [ "$allow_failure" = yes ]; then
        case $conclusion in
          failure|timed_out|cancelled)
            notice "$label" "continuing after $conclusion (attempt $attempt): https://github.com/$r/actions/runs/$id"
            return 0 ;;
        esac
      fi
      fail "$label: $conclusion (attempt $attempt): https://github.com/$r/actions/runs/$id"
    fi
    [ "$(date +%s)" -lt "$deadline" ] || next_hop
    sleep 300
  done
}

if [ "$stage" = start ]; then
  sha=$(gh api "repos/$repo/commits/main" --jq .sha)
fi
git fetch -q origin "$sha"
astro=$(git show "$sha:CMakeLists.txt" | sed -n '/^slicerastroapp_add_extension(SlicerAstro$/{n;s/^ *\([^ ]*\) \([0-9a-f]\{40\}\).*/\1 \2/p;}')
read -r astro_repo astro_sha _ <<< "$astro"
[ -n "$astro_sha" ] || fail "no SlicerAstro commit in CMakeLists.txt"
astro_run=$(gh api "repos/$astro_repo/actions/workflows/extension.yml/runs?head_sha=$astro_sha&per_page=20" \
  --jq '.workflow_runs[0] | select(.) | "\(.id) \(.status) \(.conclusion)"')
read -r astro_run astro_status astro_conclusion <<< "$astro_run"
[ -n "$astro_run" ] || fail "SlicerAstro CI: no run of $astro_repo extension.yml for $astro_sha"
if [ "$astro_status" = completed ] && [ "$astro_conclusion" != success ]; then
  fail "SlicerAstro CI: $astro_conclusion: https://github.com/$astro_repo/actions/runs/$astro_run"
fi

if [ "$stage" = start ]; then
  properties=Applications/SlicerAstroApp/slicer-application-properties.cmake
  version=$(for part in MAJOR MINOR PATCH; do
    git show "$sha:$properties" | sed -n "/^set(VERSION_$part\$/{n;s/[^0-9]//gp;}"
  done | paste -s -d . -)
  if [ "$stable" = true ]; then
    tag=v$version
  else
    tag=v$version-$(TZ=UTC0 git show -s --format=%cd --date=format-local:%F "$sha")
  fi
  if git ls-remote --exit-code --tags origin "refs/tags/$tag" > /dev/null; then
    fail "the tag $tag exists already (a release of another commit of the same day: delete it first)"
  fi
  notice "Release" "$tag: CI of $sha (SlicerAstro $astro_repo $astro_sha)"
  if [ "$stable" != true ]; then
    run=$(gh api "repos/$repo/actions/workflows/app.yml/runs?head_sha=$sha&event=push&branch=main&per_page=5" \
      --jq '.workflow_runs[0].id // empty')
  fi
  if [ -n "$run" ]; then
    notice "SlicerAstroApp CI" "the run of the push: https://github.com/$repo/actions/runs/$run"
  else
    run=$(start_run "SlicerAstroApp CI" main "$sha" -f release="$tag")
  fi
  stage=ci
fi

if [ "$stage" = ci ]; then
  wait_run "SlicerAstro CI" "$astro_repo" "$astro_run" no
  # The run of the push runs the tests: not run again. A platform that failed
  # (or a run cancelled by a newer push) does not stop the release: the run of
  # the tag reuses the packages that passed their smoke test and builds the
  # others.
  [ "$(gh api "repos/$repo/actions/runs/$run" --jq .event)" = push ] && rerun=no || rerun=yes
  wait_run "SlicerAstroApp CI" "$repo" "$run" "$rerun" yes

  if git ls-remote --exit-code --tags origin "refs/tags/$tag" > /dev/null; then
    fail "the tag $tag exists already"
  fi
  # "SlicerAstro X.Y.Z" or "SlicerAstro X.Y.Z Preview (YYYY-MM-DD)"
  message="SlicerAstro ${tag#v}"
  if [ "$stable" != true ]; then
    message="${message%-????-??-??} Preview (${tag: -10})"
  fi
  # an annotated tag, as by hand (BUILD.md)
  object=$(gh api "repos/$repo/git/tags" -f tag="$tag" -f object="$sha" -f type=commit \
    -f message="$message" --jq .sha)
  gh api "repos/$repo/git/refs" -f ref="refs/tags/$tag" -f sha="$object" > /dev/null
  notice "Release" "tag $tag on $sha"
  run=$(start_run "SlicerAstroApp CD" "$tag" "$sha" -f packages_run="$run")
  stage=cd
fi

wait_run "SlicerAstroApp CD" "$repo" "$run" yes
notice "Release" "$tag released: https://github.com/$repo/releases/tag/$tag"
