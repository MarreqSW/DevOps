#!/usr/bin/env bash
set -Eeuo pipefail
scripts=$(realpath "${1:?tool directory required}")
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
export FIXTURE="$work"
export PATH="$work:$PATH"
DESIRED="registry.example.invalid/app@sha256:$(printf '%064d' 1)"
export DESIRED
printf 'services: {}\n' > "$work/base.yml"
printf '{}' > "$work/override.yml"

cat > "$work/docker" <<'MOCK'
#!/usr/bin/env bash
set -Eeuo pipefail
printf '%s\n' "$*" >> "$FIXTURE/log"
case "$1 $2" in
  'ps -a') printf '123456789abc\n' ;;
  'inspect --') jq -nc '{State:{Running:true,Health:{Status:"healthy"}},Image:("sha256:" + ("1" * 64))}|[.]' ;;
  'image inspect')
    if [[ -e "$FIXTURE/running" ]]; then jq -nc --arg image "$DESIRED" '[{RepoDigests:[$image]}]'
    else printf '[{"RepoDigests":[]}]\n'; fi ;;
  'compose -p')
    if [[ " $* " == *" config "* ]]; then cat "$7"
    elif [[ " $* " == *" up "* ]]; then
      [[ " $* " == *" --no-deps --no-build --pull never "* && " $* " == *" --force-recreate app " ]]
      [[ ! -e "$FIXTURE/fail-up" ]] || exit 8
      touch "$FIXTURE/running"
    else exit 9; fi ;;
  'pull '*)
    [[ "$2" == "$DESIRED" && ! -e "$FIXTURE/fail-pull" ]] ;;
  *) exit 9 ;;
esac
MOCK
cat > "$work/curl" <<'MOCK'
#!/usr/bin/env bash
set -Eeuo pipefail
[[ "$1" == --disable && " $* " == *" --max-time 15 -- "* ]]
printf '%s' "${HTTP_FIXTURE_STATUS:-200}"
MOCK
chmod +x "$work/docker" "$work/curl"
jq -n --arg root "$work" --arg image "$DESIRED" '
  {project:"fixture", compose_files:[$root+"/base.yml",$root+"/override.yml"],
   services:[{name:"app",image:$image}],override:{services:{app:{build:".",init:true}}},
   expected:["app"]}
' > "$work/request"
[[ "$("$scripts/compose-deploy.sh" plan < "$work/request")" == '["app"]' ]]
[[ "$(cat "$work/override.yml")" == '{}' ]]
if grep -Eq '^(pull|compose)' "$work/log"; then exit 1; fi
if jq '.expected = []' "$work/request" | "$scripts/compose-deploy.sh" apply; then exit 1; fi
if jq '.services[0].image = "app:latest"' "$work/request" | "$scripts/compose-deploy.sh" apply; then exit 1; fi
touch "$work/fail-pull"
if "$scripts/compose-deploy.sh" apply < "$work/request"; then exit 1; fi
[[ "$(cat "$work/override.yml")" == '{}' ]]
rm "$work/fail-pull"
touch "$work/fail-up"
error_status=0
"$scripts/compose-deploy.sh" apply < "$work/request" 2>"$work/failure" || error_status=$?
[[ "$error_status" == 1 ]]
grep -F 'partial deployment failure at app' "$work/failure"
rm "$work/fail-up"
"$scripts/compose-deploy.sh" apply < "$work/request"
jq -e --arg image "$DESIRED" '.services.app | .image == $image and .init == true and (has("build")|not)' "$work/override.yml"
[[ "$("$scripts/compose-deploy.sh" plan < "$work/request")" == '[]' ]]

"$scripts/http-check.sh" http://example.invalid/ready 200
if HTTP_FIXTURE_STATUS=503 "$scripts/http-check.sh" http://example.invalid/ready 200; then exit 1; fi
if "$scripts/http-check.sh" file:///tmp/a 200; then exit 1; fi
"$scripts/operation-lock.sh" "$work/lock" true
exec 8>>"$work/lock"
flock -n 8
status=0
"$scripts/operation-lock.sh" "$work/lock" touch "$work/invalid" || status=$?
[[ "$status" == 75 && ! -e "$work/invalid" ]]
flock -u 8

mkdir "$work/stage"
printf 'synthetic dump\n' > "$work/stage/dump"
"$scripts/publish-backup.sh" "$work/stage" "$work/snapshot"
(cd "$work/snapshot" && sha256sum -c SHA256SUMS)
mkdir "$work/stage"
ln -s "$work/snapshot/dump" "$work/stage/link"
if "$scripts/publish-backup.sh" "$work/stage" "$work/unsafe"; then exit 1; fi
test ! -e "$work/unsafe"
