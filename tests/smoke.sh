#!/usr/bin/env sh
set -eu
url="${EKS_DEMO_URL:-http://127.0.0.1:${EKS_DEMO_PORT:-8081}}"
for i in $(seq 1 60); do
  if curl -fsS "${url}/readyz" >/dev/null 2>&1; then
    break
  fi
  sleep 2
done
curl -fsS "${url}/readyz"
curl -fsS -X PUT --data-binary 'portfolio smoke test' "${url}/artifacts/smoke.txt"
result="$(curl -fsS "${url}/artifacts/smoke.txt")"
test "$result" = "portfolio smoke test"
curl -fsS "${url}/artifacts" | grep 'smoke.txt'
printf '\nLocal round trip passed.\n'
