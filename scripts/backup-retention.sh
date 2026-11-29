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
declare -A weeks=()
daily=0
for entry in "${records[@]}"; do
  name=${entry#* }
  stamp=${name#"$prefix"}
  [[ "$stamp" =~ ^([0-9]{4})([0-9]{2})([0-9]{2})T[0-9]{6}[+-][0-9]{4}$ ]] || continue
  date_value="${BASH_REMATCH[1]}-${BASH_REMATCH[2]}-${BASH_REMATCH[3]}"
  directory="$root/$name"
  [[ -d "$directory" && ! -L "$directory" && -O "$directory" &&
     -f "$directory/$marker" && ! -L "$directory/$marker" &&
     -s "$directory/SHA256SUMS" && ! -L "$directory/SHA256SUMS" ]] || continue
  [[ "$(stat --format '%d' -- "$directory")" == "$device" ]] || continue
  week=$(date -d "$date_value" '+%G-W%V' 2>/dev/null) || continue
  if (( daily < keep_daily )); then
    daily=$((daily + 1))
  elif [[ ! -v weeks[$week] ]] && (( ${#weeks[@]} < keep_weekly )); then
    weeks[$week]=1
  else
    printf '%s\n' "$name"
    if [[ "$operation" == prune ]]; then
      find "$directory" -xdev -depth -delete
    fi
  fi
done
