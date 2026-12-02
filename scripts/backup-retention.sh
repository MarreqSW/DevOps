#!/usr/bin/env bash
# Plan or prune dated backup snapshots in a caller-owned directory.
set -Eeuo pipefail
umask 077
export LC_ALL=C
fail() { printf 'backup-retention: %s\n' "$*" >&2; exit 1; }
if [[ $# != 6 || ( "$1" != plan && "$1" != prune ) ||
      ! "$3" =~ ^[A-Za-z][A-Za-z0-9_-]*-$ || ! "$4" =~ ^[0-9]{1,6}$ ||
      ! "$5" =~ ^[0-9]{1,6}$ || ! "$6" =~ ^[A-Za-z0-9][A-Za-z0-9_.-]*$ ]]; then
  printf 'Usage: backup-retention.sh {plan|prune} ROOT PREFIX- KEEP_DAILY KEEP_WEEKLY METADATA_FILE\n' >&2
  exit 2
fi
operation=$1 prefix=$3 keep_daily=$((10#$4)) keep_weekly=$((10#$5)) marker=$6
[[ -d "$2" && ! -L "$2" && -O "$2" ]] || fail 'root must be a caller-owned directory'
root=$(realpath -e -- "$2")
[[ "$root" != / ]] || fail 'the filesystem root is not a backup directory'
device=$(stat --format '%d' -- "$root")

# Order by the same snapshot mtime as the original daily retention policy.
mapfile -d '' -t records < <(
  find "$root" -mindepth 1 -maxdepth 1 -type d -name "$prefix*" -printf '%T@ %f\0' |
    sort -z -k1,1nr && printf '\0'
)
(( ${#records[@]} > 0 )) && [[ -z "${records[-1]}" ]] || fail 'could not enumerate snapshots'
(( keep_daily + keep_weekly > 0 )) || fail 'retention must keep at least one snapshot'
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT

verify_snapshot() (
  cd -- "$1" || return 1
  local_bad=$(find . -xdev ! -type f ! -type d -print -quit) || return 1
  [[ -z "$local_bad" ]] || return 1
  tree_devices=$(find . -xdev -printf '%D\n' | sort -u) || return 1
  [[ "$tree_devices" == "$device" ]] || return 1
  # Only locally enumerated files are opened. Compare entire checksum sets
  # so a missing entry, a duplicate, or a reference outside the tree fails.
  find . -xdev -type f ! -path ./SHA256SUMS -print0 |
    sort -z | xargs -0r sha256sum > "$work/computed" || return 1
  [[ -s "$work/computed" ]] || return 1
  # Accept GNU text or binary markers and historic paths with or without ./.
  normalize() {
    sed -E 's/^(\\?[0-9a-fA-F]{64}) [ *](\.\/)?/\L\1\E  /' "$1" | sort
  }
  normalize "$work/computed" > "$work/actual" &&
    normalize SHA256SUMS > "$work/expected" &&
    cmp -s -- "$work/actual" "$work/expected"
)

declare -A weeks=()
expired=()
daily=0
for entry in "${records[@]}"; do
  name=${entry#* }
  stamp=${name#"$prefix"}
  [[ "$stamp" =~ ^([0-9]{4})([0-9]{2})([0-9]{2})T[0-9]{6}[+-][0-9]{4}$ ]] || continue
  date_value="${BASH_REMATCH[1]}-${BASH_REMATCH[2]}-${BASH_REMATCH[3]}"
  directory="$root/$name"
  [[ -d "$directory" && ! -L "$directory" && -O "$directory" ]] || continue
  [[ "$(stat --format '%d' -- "$directory")" == "$device" ]] || continue
  week=$(date -d "$date_value" '+%G-W%V' 2>/dev/null) || continue
  if [[ ! -f "$directory/$marker" || -L "$directory/$marker" ||
        ! -f "$directory/SHA256SUMS" || ! -s "$directory/SHA256SUMS" ||
        -L "$directory/SHA256SUMS" ]] || ! verify_snapshot "$directory"; then
    printf 'backup-retention: preserving unverified snapshot %s\n' "$name" >&2
    continue
  fi
  if (( daily < keep_daily )); then
    daily=$((daily + 1))
  elif [[ ! -v weeks[$week] ]] && (( ${#weeks[@]} < keep_weekly )); then
    weeks[$week]=1
  else
    expired+=("$name")
  fi
done
if (( daily < keep_daily || ${#weeks[@]} < keep_weekly )); then
  printf 'backup-retention: insufficient verified daily or weekly copies; deferred pruning\n' >&2
  exit 0
fi
for name in "${expired[@]}"; do
  printf '%s\n' "$name"
  if [[ "$operation" == prune ]]; then
    find "$root/$name" -xdev -depth -delete
  fi
done
