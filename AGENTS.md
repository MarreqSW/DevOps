# Working in DevOps

DevOps maintains reusable engineering and operations mechanisms. Product
repositories own policy, test definitions, environments and configuration.
Do not move product-specific policies here without technical justification.
Do not wrap native commands without adding a meaningful capability. Never add
a mandatory DevOps dependency to ordinary Marreq development, build, test or
runtime. Never hardcode Marreq infrastructure in reusable tools.

- `scripts/` implements operational tools using Bash for system orchestration.
  Validate inputs, quote arguments, preserve failures and clean up temporary
  files. Protect secrets and use strict host verification.
- `crates/devops-cli/` contains the independent Rust CLI. Keep argument parsing
  and validation separate, commit the lockfile and test failure paths.
- `.github/workflows/` validates DevOps. Pin external actions by full revision.
- `tests/` uses disposable directories and fake remote/container commands.
  Run Cargo checks, Bash syntax checks, ShellCheck and actionlint.
- `docs/` records tool contracts, migrations, safety and compatibility. Update
  them and `CHANGELOG.md` with externally visible changes.

Keep DevOps buildable and testable without Marreq. Test product integrations
both with and without the optional checkout. Production operations require
explicit authorization. Never dispatch, deploy, back up or restore production
to verify a change.

The committed `OPERATIONS_API` marker is part of the operator-facing compatibility contract. Update it only for a breaking change.
