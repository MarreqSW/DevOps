#!/usr/bin/env bash
set -Eeuo pipefail

cli=$(realpath "${1:?path to the devops binary required}")
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
repo="$work/product with spaces"
pin=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa

git init --quiet "$repo"
cd "$repo"
mkdir -p .github/workflows
git config --file .gitmodules submodule.devops.path devops
git config --file .gitmodules submodule.devops.url https://github.com/MarreqSW/DevOps.git
for pair in marreq-ci:marreq-ci release-artifacts:marreq-release deploy-production:marreq-production; do
  printf '    uses: MarreqSW/DevOps/.github/workflows/%s.yml@%s\n' "${pair#*:}" "$pin" \
    > ".github/workflows/${pair%:*}.yml"
done
git add .gitmodules .github/workflows
git update-index --add --cacheinfo "160000,$pin,devops"

"$cli" --help | grep -F 'verify-pin'
"$cli" --version | grep -E '^devops [0-9]+\.[0-9]+\.[0-9]+$'
[[ "$("$cli" verify-pin)" == "$pin" ]]
cd "$work"
[[ "$("$cli" --repo "$repo" verify-pin)" == "$pin" ]]
[[ ! -e "$repo/devops" ]]

expect_failure() {
  local expected_status=$1 status=0
  shift
  "$@" >"$work/output" 2>"$work/error" || status=$?
  [[ "$status" == "$expected_status" && ! -s "$work/output" && -s "$work/error" ]]
}

expect_failure 2 "$cli" --repo
expect_failure 1 "$cli" --repo "$work" verify-pin
git -C "$repo" config --file .gitmodules submodule.devops.url https://example.invalid/DevOps.git
git -C "$repo" add .gitmodules
expect_failure 1 "$cli" --repo "$repo" verify-pin

git -C "$repo" config --file .gitmodules submodule.devops.url https://github.com/MarreqSW/DevOps.git
sed -i "s/$pin/main/" "$repo/.github/workflows/release-artifacts.yml"
git -C "$repo" add .gitmodules .github/workflows/release-artifacts.yml
expect_failure 1 "$cli" --repo "$repo" verify-pin
