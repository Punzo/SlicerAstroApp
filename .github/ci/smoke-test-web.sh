#!/bin/bash
# Smoke test of the web image (Docker/web): the container serves the web page
# (HTTPS, with the password), starts SlicerAstro on its desktop by itself, the
# libraries of the package are all found, and smoke_test.py passes in the
# desktop of the container.
#
#   smoke-test-web.sh <image> [<screenshot.png>]
set -euo pipefail

IMAGE=$1
SCREENSHOT=${2:-}
CI_DIR=$(cd "$(dirname "$0")" && pwd)
NAME=slicerastro-web-smoke-$$
LOG=$(mktemp)
PORT=${SMOKE_WEB_PORT:-13001}
PASSWORD=smoke-$$

cleanup() {
  status=$?
  if [ "$status" -ne 0 ]; then
    echo "== container log"
    docker logs "$NAME" 2>&1 | tail -n 80 || true
  fi
  docker rm -f "$NAME" > /dev/null 2>&1 || true
  rm -f "$LOG"
  exit "$status"
}
trap cleanup EXIT

docker run -d --name "$NAME" --shm-size=1g -p "127.0.0.1:$PORT:3001" \
  -e PASSWORD="$PASSWORD" -v "$CI_DIR:/ci:ro" "$IMAGE" > /dev/null

echo "== web page"
code=000
for _ in $(seq 90); do
  code=$(curl -sk -o /dev/null -w '%{http_code}' -u "slicerastro:$PASSWORD" "https://127.0.0.1:$PORT/" || true)
  [ "$code" = 200 ] && break
  sleep 2
done
if [ "$code" != 200 ]; then
  echo "The web page did not answer (HTTP $code)" >&2
  exit 1
fi
code=$(curl -sk -o /dev/null -w '%{http_code}' "https://127.0.0.1:$PORT/" || true)
if [ "$code" != 401 ]; then
  echo "The web page answered without the password (HTTP $code)" >&2
  exit 1
fi
echo "HTTPS 200 with the password, 401 without"

echo "== application started by the desktop"
started=
for _ in $(seq 90); do
  if docker exec "$NAME" pgrep -u abc -f SlicerAstroApp-real > /dev/null; then
    started=1
    break
  fi
  sleep 2
done
if [ -z "$started" ]; then
  echo "SlicerAstro did not start" >&2
  exit 1
fi
echo "SlicerAstro is running"

echo "== libraries"
docker exec "$NAME" /ci/check-linux-libraries.sh /opt/SlicerAstro/

echo "== smoke test in the desktop of the container"
docker exec -u abc -e DISPLAY=:1 "$NAME" bash -c \
  'mkdir -p /tmp/smoke-home && HOME=/tmp/smoke-home timeout 900 /opt/SlicerAstro/SlicerAstro --no-splash --testing --python-script /ci/smoke_test.py' \
  > "$LOG" 2>&1 || true
grep "^SMOKE" "$LOG" || true
if ! grep -q "^SMOKE PASSED" "$LOG"; then
  echo "== smoke test output"
  tail -n 80 "$LOG"
  exit 1
fi

if [ -n "$SCREENSHOT" ]; then
  # the desktop with SlicerAstro (started again by the watchdog if the smoke
  # test closed it)
  sleep 20
  docker exec -u abc -e DISPLAY=:1 "$NAME" bash -c 'xwd -root -silent > /tmp/screen.xwd'
  docker cp "$NAME:/tmp/screen.xwd" "${SCREENSHOT%.png}.xwd"
  if command -v magick > /dev/null; then
    magick "${SCREENSHOT%.png}.xwd" "$SCREENSHOT" && rm "${SCREENSHOT%.png}.xwd"
  elif command -v convert > /dev/null; then
    convert "${SCREENSHOT%.png}.xwd" "$SCREENSHOT" && rm "${SCREENSHOT%.png}.xwd"
  fi
fi
echo "== web image smoke test passed"
