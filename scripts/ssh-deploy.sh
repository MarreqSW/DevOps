#!/usr/bin/env bash
# Restricted deployment transport. The caller authorizes the release and host.
set -Eeuo pipefail
umask 077
export LC_ALL=C

fail() { printf 'ssh-deploy: %s\n' "$*" >&2; exit 2; }
[[ $# == 3 ]] || fail 'usage: ssh-deploy.sh {deploy|rollback} RELEASE {true|false}'
action=$1 release=$2 dry_run=$3
[[ "$action" == deploy || "$action" == rollback ]] || fail 'invalid action'
[[ "$release" =~ ^[a-zA-Z0-9][a-zA-Z0-9._-]{0,127}$ ]] || fail 'invalid release identifier'
[[ "$dry_run" == true || "$dry_run" == false ]] || fail 'invalid dry-run value'
host=${DEPLOY_SSH_HOST:-}
user=${DEPLOY_SSH_USER:-}
port=${DEPLOY_SSH_PORT:-22}
[[ "$host" =~ ^[a-zA-Z0-9:][a-zA-Z0-9.:%_-]*$ ]] || fail 'invalid SSH host'
[[ "$user" =~ ^[a-zA-Z0-9_][a-zA-Z0-9_.-]*$ ]] || fail 'invalid SSH user'
if [[ ! "$port" =~ ^[0-9]{1,5}$ ]] || (( 10#$port < 1 || 10#$port > 65535 )); then
  fail 'invalid SSH port'
fi
[[ -n "${DEPLOY_SSH_KNOWN_HOSTS:-}" && -n "${DEPLOY_SSH_PRIVATE_KEY:-}" ]] ||
  fail 'SSH key and verified known_hosts are required'

limit=${DEPLOY_SSH_TIMEOUT_SECONDS:-}
ssh_command=(ssh)
if [[ -n "$limit" ]]; then
  [[ "$limit" =~ ^[1-9][0-9]{0,4}$ ]] || fail 'invalid SSH timeout'
  (( limit <= 86400 )) || fail 'invalid SSH timeout'
  ssh_command=(timeout --kill-after=5 "$limit" ssh)
fi
ssh_dir=$(mktemp -d)
trap 'rm -rf -- "$ssh_dir"' EXIT
printf '%s\n' "$DEPLOY_SSH_KNOWN_HOSTS" > "$ssh_dir/known_hosts"
printf '%s\n' "$DEPLOY_SSH_PRIVATE_KEY" > "$ssh_dir/key"
unset DEPLOY_SSH_PRIVATE_KEY

remote=("$action")
if [[ "$dry_run" == true ]]; then remote+=(--dry-run); fi
remote+=("$release")

interrupt() {
  trap '' HUP INT TERM
  if [[ -n "$limit" ]]; then
    kill -TERM -- "-$active" "$active" 2>/dev/null || true
  else
    kill -TERM "$active" 2>/dev/null || true
  fi
  wait "$active" 2>/dev/null || true
  exit "$1"
}

"${ssh_command[@]}" -F /dev/null -i "$ssh_dir/key" \
  -o IdentitiesOnly=yes -o BatchMode=yes -o StrictHostKeyChecking=yes \
  -o UserKnownHostsFile="$ssh_dir/known_hosts" -o GlobalKnownHostsFile=/dev/null \
  -o ForwardAgent=no -o ClearAllForwardings=yes -o ConnectTimeout=15 \
  -p "$port" -- "$user@$host" "${remote[@]}" &
active=$!
trap 'interrupt 129' HUP
trap 'interrupt 130' INT
trap 'interrupt 143' TERM
wait "$active"
trap - HUP INT TERM
printf 'Deployment command completed for %s (%s, dry_run=%s)\n' "$release" "$action" "$dry_run"
