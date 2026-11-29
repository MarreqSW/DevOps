#!/usr/bin/env bash
# Acquire an advisory lock on a caller-owned regular file, then run a local command.
set -Eeuo pipefail
umask 077
if [[ ${1:-} == --fd ]]; then
  if [[ $# != 2 || ! "$2" =~ ^[0-9]+$ ]]; then
    printf 'Usage: operation-lock.sh --fd FILE_DESCRIPTOR\n' >&2
    exit 2
  fi
  if ! flock --exclusive --nonblock "$2"; then
    printf 'An operation holds the shared lock or the file descriptor is invalid.\n' >&2
    exit 75
  fi
  exit 0
fi
if [[ $# -lt 2 || "$1" != /* || -L "$1" || ( -e "$1" && ! -f "$1" ) ]]; then
  printf 'Usage: operation-lock.sh ABSOLUTE_LOCK_PATH COMMAND [ARG ...]\n' >&2
  exit 2
fi
lock=$1
shift
exec 9>>"$lock"
if ! flock --exclusive --nonblock 9; then
  printf 'An operation holds %s. Retry later.\n' "$lock" >&2
  exit 75
fi
exec "$@"
