#!/bin/bash
# Smoke test of the Linux package in a clean container (Docker): only the
# runtime libraries of a desktop Linux (linux-runtime-deps.sh), not the build
# tree, as on the computer of a user.
#
#   smoke-test-docker.sh <image> <packages dir> <work dir> [startup]
#
# (e.g. ubuntu:22.04). With "startup": the startup of the application of a
# previous smoke test in that work dir, as a user starts it (startup-test.sh),
# with gdb for the native stacks of a hang.
set -euo pipefail
IMAGE=$1
PACKAGES=$(cd "$2" && pwd)
WORK=$(mkdir -p "$3" && cd "$3" && pwd)
MODE=${4:-smoke}
CI_DIR="$(cd "$(dirname "$0")" && pwd)"
case "$MODE" in
  smoke)
    TOOLS=""
    TEST='/ci/smoke-test.sh /packages /work/smoke
    /ci/check-linux-libraries.sh /work/smoke/SlicerAstro-*/' ;;
  startup)
    # ps (the processes of the application) and gdb (their stacks)
    TOOLS="procps gdb"
    TEST='/ci/startup-test.sh /work/smoke' ;;
  *) echo "Unknown mode $MODE (smoke or startup)"; exit 2 ;;
esac
rm -f "$WORK/step-summary.md"
status=0
# ptrace for gdb; the summary of the step written in the work dir
docker run --rm --cap-add=SYS_PTRACE -e DEBIAN_FRONTEND=noninteractive -e OWNER="$(id -u):$(id -g)" \
  -e TOOLS="$TOOLS" -e GITHUB_STEP_SUMMARY=/work/step-summary.md \
  -v "$CI_DIR":/ci:ro -v "$PACKAGES":/packages:ro -v "$WORK":/work \
  "$IMAGE" bash -c '
    set -e
    # the files of the work directory to the user of the host at the end
    trap "chown -R \$OWNER /work" EXIT
    apt-get update -q > /dev/null
    sed "s/sudo //" /ci/linux-runtime-deps.sh | bash > /work/runtime-deps.log 2>&1 || { tail -n 30 /work/runtime-deps.log; exit 1; }
    if [ -n "$TOOLS" ]; then
      apt-get install -y -q $TOOLS >> /work/runtime-deps.log 2>&1 || { tail -n 30 /work/runtime-deps.log; exit 1; }
    fi
    '"$TEST" || status=$?
if [ -n "${GITHUB_STEP_SUMMARY:-}" ] && [ -f "$WORK/step-summary.md" ]; then
  cat "$WORK/step-summary.md" >> "$GITHUB_STEP_SUMMARY"
fi
exit "$status"
