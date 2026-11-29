#!/usr/bin/env bash
# Disposable runner fixture. Creates a unique Compose project with no volumes or host ports.
set -Eeuo pipefail
scripts=$(realpath "${1:?tool directory required}")
work=$(mktemp -d)
project="devops-fixture-$RANDOM-$$"
image=alpine@sha256:49340b346798875b5592e5d420241f2f9cfba5f47e62ebb1446a1b34734e898f
cleanup() {
  if [[ -e "$work/override.yml" ]]; then
    docker compose -p "$project" -f "$work/base.yml" -f "$work/override.yml" down >&2 || true
  fi
  rm -rf -- "$work"
}
trap cleanup EXIT
cat > "$work/base.yml" <<YAML
services:
  probe:
    image: ${image}
    command: ["sleep", "300"]
    network_mode: none
    healthcheck:
      test: ["CMD", "true"]
      interval: 1s
      timeout: 1s
      retries: 10
YAML

jq -n --arg root "$work" --arg image "$image" --arg project "$project" '
  {project:$project, compose_files:[$root+"/base.yml",$root+"/override.yml"],
   services:[{name:"probe",image:$image}],override:{},expected:["probe"]}
' > "$work/request"
[[ "$("$scripts/compose-deploy.sh" plan < "$work/request")" == '["probe"]' ]]
test ! -e "$work/override.yml"
"$scripts/operation-lock.sh" "$work/lock" "$scripts/compose-deploy.sh" apply < "$work/request"
[[ "$("$scripts/compose-deploy.sh" plan < "$work/request")" == '[]' ]]
