# MarreqSW DevOps

DevOps owns the GitHub Actions orchestration for [Marreq](https://github.com/MarreqSW/Marreq) and the tooling that verifies their integration. Marreq owns application code, local development, product tests, release inputs, runtime images and migrations. A standalone Marreq clone supports ordinary development and self-hosting. DevOps builds independently and reads a Marreq checkout only for commands that explicitly operate on it.

## Install and verify a pin

Prerequisites are Git and Rust via rustup. The workspace pins its Rust toolchain in `rust-toolchain.toml`. Bash, an actionlint build and ShellCheck are used for workflow verification.

From a standalone checkout:

```sh
git clone https://github.com/MarreqSW/DevOps.git
cd DevOps
cargo build --workspace --locked
cargo install --path crates/devops-cli --locked
devops --help
devops --version
devops --repo /path/to/Marreq verify-pin
```

From the root of an integrated Marreq checkout:

```sh
git submodule update --init devops
cargo run --locked --manifest-path devops/Cargo.toml -- --repo . verify-pin
```

`verify-pin` defaults to the current directory. Run it from the Marreq root, or pass that root explicitly with `--repo`. It reads the Git index and writes the SHA on success. It checks the exact gitlink, staged submodule path and URL, and three staged caller references. It works with an empty submodule directory. It exits with status 1 for an invalid or unavailable configuration and status 2 for invalid command arguments. It does no network or deployment work. Stage the intended files before checking a proposed update.

## Workflows and versioning

| File | Responsibility |
| --- | --- |
| `.github/workflows/ci.yml` | Standalone Rust, shell and workflow checks |
| `.github/workflows/marreq-ci.yml` | Marreq PR gates, isolated database/container tests, audits and coverage |
| `.github/workflows/marreq-release.yml` | Coordinated product tag authorization, validation, publication and post-publication deployment |
| `.github/workflows/marreq-production.yml` | Manual authorization for redeploy or rollback of a published product tag |
| `.github/workflows/production-ssh.yml` | Protected and serialized SSH handoff shared by both entry points |
| `crates/devops-cli/` | Dependency-free integration pin verifier |
| `tests/` | Disposable Git fixture and an offline Bash test of the SSH handoff |
| `docs/marreq-migration.md` | Audited boundaries, settings, verification and rollback |

Marreq keeps the event triggers. Reusable product workflows run in the caller's repository context and check out the caller's source when needed. The GitHub Actions service resolves the DevOps workflow at its pinned SHA. All workflow steps use runner tools or scripts from the checked-out Marreq revision. Internal reusable calls use the same DevOps commit. [GitHub reusable workflows reference](https://docs.github.com/en/actions/reference/workflows-and-actions/reusing-workflow-configurations)

DevOps CLI and workflows have their own changelog and use Semantic Versioning. For deployment of a workflow change, update the Marreq gitlink and all three workflow references together. Select a full SHA reachable from DevOps `main`. If the DevOps PR is squash-merged or rebased, use the resulting main-history SHA. Check it with `verify-pin`, then rerun Marreq CI. The CLI version describes the workspace, and the commit defines the exact workflow contract. Review caller inputs, environment names and product command compatibility before upgrading.

## Security and operations

Ordinary PR jobs run without deployment secrets. Only the two same-repository PR coverage-reporting jobs request PR comment permission. Fork and Dependabot runs use summaries and artifacts. Tagged publication and production use Marreq's `release-publication` and `production` environments. The shared SSH job verifies the caller and uses Marreq's configured host keys and restricted identity. Operators retain the existing deployment host, migration and recovery procedures. See [Marreq's production runbook](https://github.com/MarreqSW/Marreq/blob/main/docs/developer/continuous-deployment.md).

The manual Marreq workflow defaults to dry run. It reaches the authorized host for read-only release validation, so local SSH testing uses a stand-in process. For application rollback, follow the host runbook and migration compatibility checks. Database recovery requires a separate verified recovery procedure.

## Test and contribute

Open a focused PR against `main` using Conventional Commits. Update the changelog for externally visible changes. Check both the standalone workspace and any affected Marreq workflows. Existing code extracted from Marreq and this workspace use AGPL-3.0-or-later. See [LICENSE](LICENSE).

```sh
cargo fmt --all -- --check
cargo clippy --workspace --all-targets --locked -- -D warnings
cargo test --workspace --locked
cargo build --workspace --locked
bash -n tests/verify-pin.sh
bash -n tests/production-ssh.sh
shellcheck tests/*.sh
bash tests/verify-pin.sh target/debug/devops
bash tests/production-ssh.sh .github/workflows/production-ssh.yml
actionlint
```

If the pin check fails, inspect `git ls-files --stage -- devops`, `git diff --cached -- .gitmodules .github/workflows` and `git submodule status -- devops`. If a workflow cannot resolve its reference, verify that the full commit is accessible from DevOps and that the Marreq Actions policy allows public reusable workflows. For product failures, open the failed nested job and inspect its summary and artifacts. For production configuration or recovery, use the Marreq operator runbook.
