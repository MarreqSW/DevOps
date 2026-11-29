# Working in DevOps

DevOps maintains reusable engineering orchestration for MarreqSW. Marreq supplies product source, configuration, test definitions, release evidence contracts, and runtime scripts. Never make DevOps a mandatory build, test, runtime, image, or startup dependency for ordinary Marreq use.

- `.github/workflows/` owns the independent and reusable Actions jobs. Keep event triggers and environment ownership in the product repository. Pin external actions by full commit. Preserve gates, evidence, and failure propagation.
- `crates/devops-cli/` owns the standalone Rust binary. Keep CLI parsing separate from repository checks. Report errors with actionable context and use meaningful exit codes. Prefer the standard library for simple tasks, avoid unsafe Rust, and commit the workspace lockfile.
- `tests/` owns isolated integration fixtures. Use Bash for small adapters and fixtures with strict mode, quoted arguments, temporary files and cleanup traps. Use ShellCheck, actionlint with ShellCheck available, and the Cargo checks from the README.
- `docs/` describes integration boundaries, compatibility, host prerequisites and rollback. Update those descriptions and `CHANGELOG.md` when behavior, supported inputs, or workflow contracts change.

Changes must compile and test without a Marreq checkout. When verifying integration, use a separate pinned product checkout and test both empty and initialized submodule states. Preserve ordinary Marreq development, self-hosting and databases. Use disposable databases and fake external processes for tests. Production operations require explicit authorization. Never dispatch a production release, deployment, backup, restore or disruptive test while validating a change. Keep environment secrets with their protected jobs and preserve strict SSH host verification. Leave release and merge decisions with maintainers.
