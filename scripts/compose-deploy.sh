#!/usr/bin/env bash
# Read a JSON deployment request on stdin. See docs/tool-contracts.md.
set -Eeuo pipefail
umask 077
export LC_ALL=C

fail() { printf 'compose-deploy: %s\n' "$*" >&2; exit 1; }
operation=${1:-}
if [[ $# != 1 || "$operation" != plan && "$operation" != apply ]]; then
  printf 'Usage: compose-deploy.sh {plan|apply} < request.json\n' >&2
  exit 2
fi
for executable in jq timeout docker; do
  command -v "$executable" >/dev/null || fail "missing command: $executable"
done
request=$(cat)
jq -e --arg operation "$operation" '
  def clean: type == "string" and (test("[[:cntrl:]]") | not);
  def service: clean and test("^[a-zA-Z0-9][a-zA-Z0-9_.-]*$");
  def image: clean and test("^[a-z0-9][a-z0-9./:_-]*@sha256:[0-9a-f]{64}$") and (endswith("@sha256:" + ("0" * 64)) | not);
  type == "object" and (.project | clean and test("^[a-z0-9][a-z0-9_-]*$")) and
  (.compose_files | type == "array" and length >= 2 and all(.[]; clean and startswith("/")) and length == (unique | length)) and
  (.services | type == "array" and length > 0 and all(.[]; (.name | service) and (.image | image))
     and length == (map(.name) | unique | length)) and
  (if $operation == "apply" then
    (.expected | type == "array" and all(.[]; service)) and
    (.override | type == "object" and ((.services // {}) | type == "object"))
   else true end)
' <<< "$request" >/dev/null || fail 'invalid deployment request'

project=$(jq -r '.project' <<< "$request")
mapfile -t files < <(jq -r '.compose_files[]' <<< "$request")
mapfile -t names < <(jq -r '.services[].name' <<< "$request")
mapfile -t images < <(jq -r '.services[].image' <<< "$request")
override=${files[-1]}
compose=(docker compose -p "$project")
for file in "${files[@]:0:${#files[@]}-1}"; do
  [[ -f "$file" ]] || fail "missing Compose file: $file"
  compose+=(-f "$file")
done
if [[ -L "$override" || ( -e "$override" && ! -f "$override" ) ]]; then
  fail 'release override must be a regular file'
fi

matches_target() {
  local service=$1 desired=$2 ids container image_id digests
  ids=$(timeout 30 docker ps -a --no-trunc \
    --filter "label=com.docker.compose.project=$project" \
    --filter "label=com.docker.compose.service=$service" \
    --format '{{.ID}}') || fail "could not list containers for $service"
  [[ -n "$ids" ]] || return 1
  [[ "$ids" =~ ^[a-f0-9]{12,64}$ ]] || fail "ambiguous or invalid container identity for $service"
  container=$(timeout 30 docker inspect -- "$ids") || fail "could not inspect $service"
  jq -e 'type == "array" and length == 1 and (.[0].State.Running | type == "boolean")'     <<< "$container" >/dev/null || fail "invalid container state for $service"
  if ! jq -e '.[0].State | .Running == true and ((.Health.Status // "healthy") == "healthy")' \
      <<< "$container" >/dev/null; then
    return 1
  fi
  image_id=$(jq -er '.[0].Image | select(test("^sha256:[a-f0-9]{64}$"))' <<< "$container") ||
    fail "missing image identity for $service"
  digests=$(timeout 30 docker image inspect -- "$image_id") || fail "could not inspect image for $service"
  jq -e 'type == "array" and length == 1 and ((.[0].RepoDigests // []) | type == "array")'     <<< "$digests" >/dev/null || fail "invalid image evidence for $service"
  jq -e --arg desired "$desired" '
    def canonical: sub("^(docker[.]io/)(library/)?"; "");
    (.[0].RepoDigests // []) | map(canonical) | index($desired | canonical) != null
  ' \
    <<< "$digests" >/dev/null
}

changed=()
selected=()
for i in "${!names[@]}"; do
  if ! matches_target "${names[i]}" "${images[i]}"; then
    changed+=("${names[i]}")
    selected+=("$i")
  fi
done
plan=$(jq -cn '$ARGS.positional' --args "${changed[@]}")
if [[ "$operation" == plan ]]; then
  printf '%s\n' "$plan"
  exit 0
fi
jq -e --argjson plan "$plan" '.expected == $plan' <<< "$request" >/dev/null ||
  fail 'live plan changed after approval. Re-run preflight'
(( ${#selected[@]} )) || exit 0

candidate=$(mktemp -- "${override%/*}/.deployment-override.XXXXXX.yml")
trap 'rm -f -- "$candidate"' EXIT
jq --argjson services "$(jq -c '.services' <<< "$request")" '
  .override | del(._comment) |
  reduce $services[] as $service (.;
    .services[$service.name] |= (. // {} | del(.build) |
      .image = $service.image | .pull_policy = "never"))
' <<< "$request" > "$candidate"
configured=$(timeout 60 "${compose[@]}" -f "$candidate" config --format json 2>/dev/null) ||
  fail 'Compose rejected the proposed override'
jq -e --argjson services "$(jq -c '.services' <<< "$request")" '
  .services as $actual | all($services[]; $actual[.name].image == .image)
' <<< "$configured" >/dev/null || fail 'resolved Compose images differ from the requested digests'

for i in "${selected[@]}"; do
  timeout 600 docker pull "${images[i]}" || fail "image pull failed for ${names[i]}"
done
mv -fT -- "$candidate" "$override"
completed=()
for i in "${selected[@]}"; do
  service=${names[i]}
  if ! timeout 300 "${compose[@]}" -f "$override" up -d --no-deps --no-build --pull never \
      --wait --wait-timeout 180 --force-recreate "$service" ||
      ! matches_target "$service" "${images[i]}"; then
    fail "partial deployment failure at $service. Verified services: ${completed[*]:-(none)}"
  fi
  completed+=("$service")
done
printf 'Updated and verified services: %s\n' "${completed[*]}"
