# MarreqSW DevOps

DevOps is an independently maintained, versioned and reusable engineering and
operations toolbox for MarreqSW. It provides selective Docker Compose updates,
restricted SSH transport, shared operations locks, bounded HTTP checks and
verified backup publication. Product repositories own their workflows, test
selections, authorization, environments and deployment configuration.

## Use the toolbox
The versioned `OPERATIONS_API` file identifies the script contract used by product installers.

Clone it independently or initialize the optional `devops/` submodule in a
product checkout. The operational tools are Bash executables and run without a
Rust build on the target host. Use [the tool contracts](docs/tool-contracts.md)
for commands, prerequisites, configuration, failure handling and dry runs.

```sh
git clone https://github.com/MarreqSW/DevOps.git
git -C DevOps checkout --detach FULL_SHA_FROM_DEVOPS_MAIN
DevOps/scripts/http-check.sh https://example.invalid/health 200
```

To check an adopted revision, build or install the independent Rust pin
verifier. It reads the product Git index and checks the optional checkout when
initialized. Run from that product's root or specify `--repo`. It uses no
network and works with an empty submodule directory.

```sh
cargo build --manifest-path DevOps/Cargo.toml --workspace --locked
DevOps/target/debug/devops --repo /path/to/product verify-pin
```

DevOps CI checks DevOps itself. Product-owned workflows can opt in by checking
out their pinned gitlink for an advanced job. Marreq uses the same explicit
pin for the protected runner and deployed host checkout. Standard Marreq
development, builds, ordinary tests and runtime work from the product alone.
See the [Marreq migration and adoption record](docs/marreq-migration.md).

## Marreq release and API tools

Build the two standalone CLIs with `cargo build --locked -p marreq-release
-p marreq-contracts`. Run `npm ci` here to enable the OpenAPI bundler and
TypeScript generator. The contracts CLI uses the checksum-pinned oasdiff
installed by `scripts/install-oasdiff.sh`. Put its directory on `PATH` or set
`OASDIFF` to the binary path when running locally.

Run the CLIs from the product checkout or pass `--repo /path/to/Marreq`.
`marreq-release check` reads the working tree by default. CI passes explicit
candidate and base revisions where it compares committed metadata. Only
`marreq-release sync` without `--check` modifies registry mirrors. The
coordinated release command expects the Marreq workflow environment and runs
from the authorized product checkout. See the [tool contracts](docs/tool-contracts.md).

## Validate and contribute

Use the pinned Rust toolchain from `rust-toolchain.toml`, Bash, ShellCheck,
actionlint and jq. The operation tests use fake infrastructure.

```sh
npm ci
scripts/install-oasdiff.sh
export PATH="$HOME/.cache/marreq-contracts:$PATH"
cargo fmt --all -- --check
cargo clippy --workspace --all-targets --locked -- -D warnings
cargo test --workspace --locked
cargo build --workspace --locked
shellcheck scripts/*.sh tests/*.sh
bash tests/verify-pin.sh target/debug/devops
bash tests/production-ssh.sh scripts/ssh-deploy.sh
bash tests/operations.sh scripts
bash tests/storage.sh scripts
actionlint
```

Open a focused Conventional Commit PR against `main`. Update the changelog and
the tool contract for externally visible interface changes. Select a DevOps
main-history commit for adoption and verify product compatibility at that pin.
DevOps versions its CLI and tool contracts independently using Semantic
Versioning. This repository uses the [AGPL-3.0-or-later license](LICENSE).
