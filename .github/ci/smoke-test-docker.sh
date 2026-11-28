#!/bin/bash
# Smoke test of the Linux package in a clean container (Docker): only the
# runtime libraries of a desktop Linux (linux-runtime-deps.sh), not the build
# tree, as on the computer of a user.
#
#   smoke-test-docker.sh <image> <packages dir> <work dir>    (e.g. ubuntu:22.04)
set -euo pipefail
IMAGE=$1
PACKAGES=$(cd "$2" && pwd)
WORK=$(mkdir -p "$3" && cd "$3" && pwd)
CI_DIR="$(cd "$(dirname "$0")" && pwd)"
docker run --rm -e DEBIAN_FRONTEND=noninteractive -e OWNER="$(id -u):$(id -g)" \
  -v "$CI_DIR":/ci:ro -v "$PACKAGES":/packages:ro -v "$WORK":/work \
  "$IMAGE" bash -c '
    set -e
    # the files of the work directory to the user of the host at the end
    trap "chown -R \$OWNER /work" EXIT
    apt-get update -q > /dev/null
    sed "s/sudo //" /ci/linux-runtime-deps.sh | bash > /work/runtime-deps.log 2>&1 || { tail -n 30 /work/runtime-deps.log; exit 1; }
    /ci/smoke-test.sh /packages /work/smoke
    /ci/check-linux-libraries.sh /work/smoke/SlicerAstro-*/'
