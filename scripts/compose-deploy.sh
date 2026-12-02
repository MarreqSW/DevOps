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
monotonic_ms() {
  local elapsed seconds fraction
  read -r elapsed _ </proc/uptime
  seconds=${elapsed%.*}
  fraction=${elapsed#*.}
  clock_ms=$((10#$seconds * 1000 + 10#$fraction * 10))
}
monotonic_ms
started_ms=$clock_ms
request=$(cat)
jq -e --arg operation "$operation" '
  def clean: type == "string" and (test("[[:cntrl:]]") | not);
  def service: clean and test("^[a-zA-Z0-9][a-zA-Z0-9_.-]*$");
  def image: clean and test("^[a-z0-9][a-z0-9./:_-]*@sha256:[0-9a-f]{64}$") and (endswith("@sha256:" + ("0" * 64)) | not);
  type == "object" and
  ((if has("timeout_seconds") then .timeout_seconds else 900 end) |
     type == "number" and . == floor and . >= 1 and . <= 86400) and
  (.project | clean and test("^[a-z0-9][a-z0-9_-]*$")) and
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

budget=$(jq -r '.timeout_seconds // 900' <<< "$request")
deadline=$((started_ms + budget * 1000))
work=$(mktemp -d)
candidate=
active=
phase=plan
service=-
completed=()
cleanup() {
  [[ -z "$candidate" ]] || rm -f -- "$candidate"
  rm -rf -- "$work"
}
stop_active() {
  [[ -n "$active" ]] || return 0
  # GNU timeout runs the Docker client in its process group. Signal the
  # monitor too, in case the signal arrived before it established the group.
  kill -TERM -- "-$active" "$active" 2>/dev/null || true
  local end
  monotonic_ms
  end=$((clock_ms + 5000))
  while kill -0 -- "-$active" 2>/dev/null || kill -0 "$active" 2>/dev/null; do
    monotonic_ms
    (( clock_ms < end )) || break
    sleep 0.05
  done
  kill -KILL -- "-$active" "$active" 2>/dev/null || true
  wait "$active" 2>/dev/null || true
  active=
}
diagnostic() {
  printf 'compose-deploy: %s in %s at %s. Verified services: %s\n'     "$1" "$phase" "$service" "${completed[*]:-(none)}" >&2
}
interrupt() {
  trap '' HUP INT TERM
  stop_active
  diagnostic 'interrupted'
  exit "$1"
}
trap cleanup EXIT
trap 'interrupt 129' HUP
trap 'interrupt 130' INT
trap 'interrupt 143' TERM
timed_out() { diagnostic 'timeout'; exit 124; }
check_budget() {
  monotonic_ms
  remaining_ms=$((deadline - clock_ms))
  (( remaining_ms > 0 )) || timed_out
}
docker_command() {
  local limit_ms=$(($1 * 1000)) duration status=0
  shift
  check_budget
  (( limit_ms <= remaining_ms )) || limit_ms=$remaining_ms
  printf -v duration '%d.%03ds' "$((limit_ms / 1000))" "$((limit_ms % 1000))"
  timeout --kill-after=5 "$duration" "$@" > "$work/output" &
  active=$!
  wait "$active" || status=$?
  # The monitor already sends SIGKILL on expiry. Reap any surviving group
  # members on timeout before the caller can release its operations lock.
  if (( status == 124 || status == 137 )); then
    stop_active
    timed_out
  fi
  active=
  return "$status"
}

matches_target() {
  local name=$1 desired=$2 id oneoff image_id
  local -a ids=()
  docker_command 30 docker ps -a --no-trunc     --filter "label=com.docker.compose.project=$project"     --filter "label=com.docker.compose.service=$name"     --format '{{.ID}}{{"\t"}}{{.Label "com.docker.compose.oneoff"}}' ||
    fail "could not list containers for $name"
  while IFS=$'\t' read -r id oneoff; do
    [[ "$id" =~ ^[a-f0-9]{12,64}$ ]] || fail "invalid container identity for $name"
    case "${oneoff,,}" in
      true) continue ;;
      false|'') ids+=("$id") ;;
      *) fail "invalid one-off label for $name" ;;
    esac
  done < "$work/output"
  (( ${#ids[@]} > 0 )) || return 1
  (( ${#ids[@]} == 1 )) || fail "ambiguous container identity for $name"
  docker_command 30 docker inspect -- "${ids[0]}" || fail "could not inspect $name"
  jq -e 'type == "array" and length == 1 and (.[0].State.Running | type == "boolean")'     "$work/output" >/dev/null || fail "invalid container state for $name"
  if ! jq -e '.[0].State | .Running == true and ((.Health.Status // "healthy") == "healthy")'       "$work/output" >/dev/null; then
    return 1
  fi
  image_id=$(jq -er '.[0].Image | select(test("^sha256:[0-9a-f]{64}$"))' "$work/output") ||
    fail "missing image identity for $name"
  docker_command 30 docker image inspect -- "$image_id" || fail "could not inspect image for $name"
  jq -e 'type == "array" and length == 1 and ((.[0].RepoDigests // []) | type == "array")'     "$work/output" >/dev/null || fail "invalid image evidence for $name"
  jq -e --arg desired "$desired" '
    def canonical: sub("^(docker[.]io/)(library/)?"; "");
    (.[0].RepoDigests // []) | map(canonical) | index($desired | canonical) != null
  ' "$work/output" >/dev/null
}

changed=()
selected=()
for i in "${!names[@]}"; do
  service=${names[i]}
  if ! matches_target "$service" "${images[i]}"; then
    changed+=("$service")
    selected+=("$i")
  fi
done
plan=$(jq -cn '$ARGS.positional' --args "${changed[@]}")
check_budget
if [[ "$operation" == plan ]]; then
  printf '%s\n' "$plan"
  exit 0
fi
jq -e --argjson plan "$plan" '.expected == $plan' <<< "$request" >/dev/null ||
  fail 'live plan changed after approval. Re-run preflight'

phase=config
service=-
candidate=$(mktemp -- "${override%/*}/.deployment-override.XXXXXX.yml")
jq -S --argjson services "$(jq -c '.services' <<< "$request")" '
  .override | del(._comment) |
  reduce $services[] as $service (.;
    .services[$service.name] |= (. // {} | del(.build) |
      .image = $service.image | .pull_policy = "never"))
' <<< "$request" > "$candidate"
docker_command 60 "${compose[@]}" -f "$candidate" config --format json ||
  fail 'Compose rejected the proposed override'
jq -e --argjson services "$(jq -c '.services' <<< "$request")" '
  .services as $actual | all($services[]; $actual[.name].image == .image)
' "$work/output" >/dev/null || fail 'resolved Compose images differ from the requested digests'

phase=pull
for i in "${selected[@]}"; do
  service=${names[i]}
  docker_command 600 docker pull "${images[i]}" || fail "image pull failed for $service"
  cat "$work/output"
done
phase=publish
service=-
check_budget
if ! cmp -s -- "$candidate" "$override"; then
  mv -fT -- "$candidate" "$override"
fi
for i in "${selected[@]}"; do
  service=${names[i]}
  phase=recreate
  if ! docker_command 300 "${compose[@]}" -f "$override" up -d --no-deps --no-build --pull never       --wait --wait-timeout 180 --force-recreate "$service"; then
    fail "partial deployment failure at $service. Verified services: ${completed[*]:-(none)}"
  fi
  cat "$work/output"
  phase=verify
  if ! matches_target "$service" "${images[i]}"; then
    fail "partial deployment failure at $service. Verified services: ${completed[*]:-(none)}"
  fi
  completed+=("$service")
done
check_budget
printf 'Updated and verified services: %s\n' "${completed[*]:-(none)}"
