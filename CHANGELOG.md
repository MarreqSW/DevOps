# Changelog

This project follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/)
and [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Bounded, digest-verified installation of operations packages and optional retention of a verified Marreq operations package in coordinated releases.

## [0.0.0] - 2026-12-02

### Added

- Independent locked Rust workspace, CI and integration pin verifier.
- Digest-pinned Compose deployment with read-only planning, drift detection,
  selective updates, and post-update health and identity checks.
- Restricted SSH transport, shared operation locking, bounded HTTP checks and
  verified backup publication with offline fixtures.
- Atomic file publication and configurable dated snapshot retention with a read-only plan.
- Marreq release validation, impact analysis and coordinated publication from
  the pinned toolbox.
- Standalone API compatibility CLI and locked OpenAPI and TypeScript tooling
  for Marreq's contract checks.

### Changed

- The optional gitlink is the single DevOps version reference.
- Product repositories own their CI, release and deployment policies.
- Deployment commands and SSH sessions have explicit time limits.

### Fixed

- Reconcile Compose overrides for empty plans and exclude one-off containers.
- Verify snapshot contents before they count toward retention quotas.
