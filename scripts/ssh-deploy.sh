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

ssh_dir=$(mktemp -d)
trap 'rm -rf -- "$ssh_dir"' EXIT
printf '%s\n' "$DEPLOY_SSH_KNOWN_HOSTS" > "$ssh_dir/known_hosts"
printf '%s\n' "$DEPLOY_SSH_PRIVATE_KEY" > "$ssh_dir/key"
unset DEPLOY_SSH_PRIVATE_KEY

remote=("$action")
if [[ "$dry_run" == true ]]; then remote+=(--dry-run); fi
remote+=("$release")

ssh -F /dev/null -i "$ssh_dir/key" \
  -o IdentitiesOnly=yes -o BatchMode=yes -o StrictHostKeyChecking=yes \
  -o UserKnownHostsFile="$ssh_dir/known_hosts" -o GlobalKnownHostsFile=/dev/null \
  -o ForwardAgent=no -o ClearAllForwardings=yes -o ConnectTimeout=15 \
  -p "$port" -- "$user@$host" "${remote[@]}"
printf 'Deployment command completed for %s (%s, dry_run=%s)\n' "$release" "$action" "$dry_run"
