#!/usr/bin/env bash
set -Eeuo pipefail

script="${1:?path to SSH transport required}"
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
export SSH_TEST_ROOT="$work"
export DEPLOY_SSH_HOST=example.invalid DEPLOY_SSH_USER=deploy DEPLOY_SSH_PORT=2222
export DEPLOY_SSH_KNOWN_HOSTS=fake-host-key DEPLOY_SSH_PRIVATE_KEY=fake-private-key
export PATH="$work:$PATH"

cat > "$work/ssh" <<'MOCK'
#!/usr/bin/env bash
set -Eeuo pipefail

[[ "$1" == -F && "$2" == /dev/null && "$3" == -i ]]
[[ -z "${DEPLOY_SSH_PRIVATE_KEY:-}" ]]
[[ "$(stat -c %a "$4")" == 600 && "$(cat "$4")" == fake-private-key ]]
dir=$(dirname "$4")
[[ "$(stat -c %a "$dir/known_hosts")" == 600 && "$(cat "$dir/known_hosts")" == fake-host-key ]]
[[ " $* " == *" -o StrictHostKeyChecking=yes "* ]]
[[ " $* " == *" -o UserKnownHostsFile=$dir/known_hosts "* ]]
[[ " $* " == *" -p 2222 -- deploy@example.invalid rollback --dry-run v1.2.3 " ]]
printf '%s\n' "$dir" > "$SSH_TEST_ROOT/invoked"
exit "${SSH_TEST_STATUS:-0}"
MOCK
chmod +x "$work/ssh"

bash "$script" rollback v1.2.3 true
[[ ! -e "$(cat "$work/invoked")" ]]
status=0
SSH_TEST_STATUS=23 bash "$script" rollback v1.2.3 true || status=$?
[[ "$status" == 23 && ! -e "$(cat "$work/invoked")" ]]
rm "$work/invoked"
if bash "$script" rollback 'v1.2.3; exit 0' true; then exit 1; fi
if DEPLOY_SSH_PORT=99999 bash "$script" rollback v1.2.3 true; then exit 1; fi
if DEPLOY_SSH_PRIVATE_KEY='' bash "$script" rollback v1.2.3 true; then exit 1; fi
test ! -e "$work/invoked"
