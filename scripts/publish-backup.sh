#!/usr/bin/env bash
# Publish a completed backup staging directory after writing and checking SHA256SUMS.
set -Eeuo pipefail
umask 077

fail() { printf 'publish-backup: %s\n' "$*" >&2; exit 1; }
if [[ $# != 2 ]]; then
  printf 'Usage: publish-backup.sh STAGING DESTINATION\n' >&2
  exit 2
fi
[[ -d "$1" && ! -L "$1" ]] || fail 'staging must be a directory'
stage=$(realpath -e -- "$1")
parent=$(realpath -e -- "$(dirname -- "$2")")
final="$parent/$(basename -- "$2")"
[[ "${stage%/*}" == "$parent" && "$stage" != "$final" && ! -e "$final" && ! -L "$final" ]] ||
  fail 'destination must be a new sibling of staging'
(
  cd "$stage"
  unsupported=$(find . ! -type f ! -type d -print -quit)
  [[ -z "$unsupported" && ! -e SHA256SUMS ]] ||
    fail 'staging must contain only regular files and directories without an existing SHA256SUMS'
  find . -type f ! -path ./SHA256SUMS -print0 | LC_ALL=C sort -z | xargs -0r sha256sum > SHA256SUMS
  [[ -s SHA256SUMS ]] || fail 'backup is empty'
  sha256sum --check --strict --status SHA256SUMS
)
chmod -R go-rwx -- "$stage"
mv -T --no-clobber -- "$stage" "$final"
[[ ! -e "$stage" ]] || fail 'destination appeared concurrently'
