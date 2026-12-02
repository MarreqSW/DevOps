#!/usr/bin/env bash
# Check one explicitly supplied HTTP health target without following redirects.
set -Eeuo pipefail
if [[ $# != 2 || ! "$1" =~ ^https?://[^[:space:]]+$ || ! "$2" =~ ^[1-5][0-9]{2}$ ]]; then
  printf 'Usage: http-check.sh URL EXPECTED_STATUS\n' >&2
  exit 2
fi
code=$(curl --disable --silent --show-error --output /dev/null --write-out '%{http_code}' \
  --proto '=http,https' --connect-timeout 5 --max-time 15 -- "$1")
if [[ "$code" != "$2" ]]; then
  printf 'HTTP health check returned %s, expected %s\n' "$code" "$2" >&2
  exit 1
fi
