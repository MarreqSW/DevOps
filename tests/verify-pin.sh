#!/usr/bin/env bash
set -Eeuo pipefail
cli=$(realpath "${1:?path to the devops binary required}")
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
repo="$work/product with spaces"
toolbox="$work/toolbox"
git init --quiet "$repo"
git init --quiet "$toolbox"
git -C "$toolbox" -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm fixture --allow-empty
pin=$(git -C "$toolbox" rev-parse HEAD)
cd "$repo"
git config --file .gitmodules submodule.devops.path devops
git config --file .gitmodules submodule.devops.url https://github.com/MarreqSW/DevOps.git
git add .gitmodules
git update-index --add --cacheinfo "160000,$pin,devops"

"$cli" --help | grep -F verify-pin
"$cli" --version | grep -E '^devops [0-9]+\.[0-9]+\.[0-9]+$'
[[ "$("$cli" verify-pin)" == "$pin" ]]
cd "$work"
[[ "$("$cli" --repo "$repo" verify-pin)" == "$pin" ]]

expect_failure() {
  local expected=$1 status=0
  shift
  "$@" >"$work/output" 2>"$work/error" || status=$?
  [[ "$status" == "$expected" && ! -s "$work/output" && -s "$work/error" ]]
}
expect_failure 2 "$cli" --repo
expect_failure 1 "$cli" --repo "$work" verify-pin
git -C "$repo" config --file .gitmodules submodule.devops.url https://example.invalid/DevOps.git
git -C "$repo" add .gitmodules
expect_failure 1 "$cli" --repo "$repo" verify-pin
git -C "$repo" config --file .gitmodules submodule.devops.url https://github.com/MarreqSW/DevOps.git
git -C "$repo" add .gitmodules
git -c protocol.file.allow=always clone -q "$toolbox" "$repo/devops"
[[ "$("$cli" --repo "$repo" verify-pin)" == "$pin" ]]
git -C "$repo/devops" -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm drift --allow-empty
expect_failure 1 "$cli" --repo "$repo" verify-pin
