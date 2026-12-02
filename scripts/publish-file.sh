#!/usr/bin/env bash
# Atomically replace a caller-owned regular file with bytes from stdin.
set -Eeuo pipefail
umask 077
fail() { printf 'publish-file: %s\n' "$*" >&2; exit 1; }
if [[ $# != 2 || "$1" != /* || ! "$2" =~ ^0[0-7]{3}$ ]]; then
  printf 'Usage: publish-file.sh ABSOLUTE_DESTINATION OCTAL_MODE < content\n' >&2
  exit 2
fi
target=$1
parent=$(dirname -- "$target")
name=$(basename -- "$target")
[[ -d "$parent" && ! -L "$target" && ( ! -e "$target" || ( -f "$target" && -O "$target" ) ) ]] ||
  fail 'destination must be in an existing directory and be absent or a caller-owned regular file'
if (( (8#$2 & 8#022) != 0 )); then fail 'destination mode allows other users to write'; fi
temporary=$(mktemp -- "$parent/.$name.XXXXXX")
trap 'unlink -- "$temporary" 2>/dev/null || true' EXIT
cat > "$temporary"
chmod -- "$2" "$temporary"
mv -fT -- "$temporary" "$target"
