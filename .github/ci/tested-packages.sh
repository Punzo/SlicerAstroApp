#!/bin/bash
# The platforms of a run of app.yml whose package can be given to the users:
# their job passed both tests of the package, "Smoke test of the package" and
# "Startup of the application" (its last attempt). A step that failed, was
# skipped or did not run, or a job that is not there, is not a pass. The
# packages are uploaded before these tests (a package that fails can be
# downloaded and examined), so an artifact alone says nothing.
#
#   tested-packages.sh <run id>
#
# Standard output: a line for each platform (linux, windows, macos-arm64,
# macos-x86_64) that passed; standard error: why the others did not. Used for
# the packages that a release takes from the CI run of its commit
# (reuse-packages.sh) and for those it publishes (the job release of app.yml).
#
# Environment: GH_TOKEN, GITHUB_REPOSITORY.
set -uo pipefail
run=$1

steps=$(gh api "repos/$GITHUB_REPOSITORY/actions/runs/$run/jobs?per_page=100" --jq '
  def result($name): [.steps[] | select(.name == $name) | .conclusion][0] // "not run";
  .jobs[] | "\(.name)\t\(result("Smoke test of the package"))\t\(result("Startup of the application"))"') || {
  echo "the jobs of run $run cannot be read" >&2
  exit 1
}

for platform in linux windows macos-arm64 macos-x86_64; do
  case $platform in
    linux) job='^linux$' ;;
    windows) job='^windows$' ;;
    macos-arm64) job='^macos \(.*arm64\)$' ;;
    macos-x86_64) job='^macos \(.*x86_64\)$' ;;
  esac
  # the pattern through the environment, as it is: awk -v would process its
  # backslashes (\( becoming a group, matching no macOS job)
  IFS=$'\t' read -r smoke startup < <(JOB="$job" awk -F '\t' '$1 ~ ENVIRON["JOB"] { print $2 "\t" $3 }' <<< "$steps" | tail -1)
  if [ "${smoke:-}" = success ] && [ "${startup:-}" = success ]; then
    echo "$platform"
  elif [ -z "${smoke:-}" ]; then
    echo "$platform: no job in run $run" >&2
  else
    echo "$platform: run $run: smoke test $smoke, startup of the application $startup" >&2
  fi
done
