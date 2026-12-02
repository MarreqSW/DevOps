#!/usr/bin/env bash
set -Eeuo pipefail
scripts=$(realpath "${1:?tool directory required}")
work=$(mktemp -d)
trap 'find "$work" -depth -delete' EXIT
printf old > "$work/file"
printf new | "$scripts/publish-file.sh" "$work/file" 0600
[[ "$(cat "$work/file")" == new && "$(stat -c %a "$work/file")" == 600 ]]
ln -s "$work/file" "$work/symlink"
if printf bad | "$scripts/publish-file.sh" "$work/symlink" 0600; then exit 1; fi
if printf bad | "$scripts/publish-file.sh" "$work/file" 0666; then exit 1; fi
[[ "$(cat "$work/file")" == new ]]
mkdir "$work/backups"
for stamp in 20261129 20261122 20261121 20261120; do
  directory="$work/backups/daily-${stamp}T030000+0000"
  mkdir "$directory"
  printf '{}\n' > "$directory/meta.json"
  (cd "$directory" && sha256sum meta.json > SHA256SUMS)
  touch -d "${stamp:0:4}-${stamp:4:2}-${stamp:6:2} 03:00 UTC" "$directory"
done
mkdir "$work/backups/.incomplete-daily"
touch "$work/backups/daily-unrelated"
ln -s "$work/backups" "$work/backups/daily-20261119T030000+0000"
expected=$'daily-20261121T030000+0000\ndaily-20261120T030000+0000'
[[ "$("$scripts/backup-retention.sh" plan "$work/backups" daily- 1 1 meta.json)" == "$expected" ]]
[[ -d "$work/backups/daily-20261121T030000+0000" ]]
[[ "$("$scripts/backup-retention.sh" prune "$work/backups" daily- 1 1 meta.json)" == "$expected" ]]
test ! -e "$work/backups/daily-20261121T030000+0000"
test -d "$work/backups/daily-20261129T030000+0000"
test -d "$work/backups/daily-20261122T030000+0000"
test -d "$work/backups/.incomplete-daily"
test -L "$work/backups/daily-20261119T030000+0000"


# Recent corrupt snapshots must never push the last verified copy out.
mkdir "$work/corrupt"
for date in 20261202 20261201 20261130; do
  snapshot="$work/corrupt/daily-${date}T030000+0000"
  mkdir "$snapshot"
  printf '{}\n' > "$snapshot/meta.json"
  printf '%s\n' "$date" > "$snapshot/dump"
  (cd "$snapshot" && sha256sum ./meta.json dump > SHA256SUMS)
  touch -d "${date:0:4}-${date:4:2}-${date:6:2} 03:00 UTC" "$snapshot"
done
printf 'corrupt\n' > "$work/corrupt/daily-20261202T030000+0000/dump"
printf 'uncovered\n' > "$work/corrupt/daily-20261201T030000+0000/extra"
for action in plan prune; do
  [[ -z "$("$scripts/backup-retention.sh" "$action" "$work/corrupt" daily- 2 0 meta.json)" ]]
done
test -f "$work/corrupt/daily-20261130T030000+0000/dump"
