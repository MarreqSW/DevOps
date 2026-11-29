# Changelog

This project follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and
[Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Standalone Rust workspace with `devops verify-pin` and independent CI.
- Reusable Marreq PR validation, coordinated release and manual deployment workflows.
- Shared protected production SSH job and offline verification of its command, key permissions and error handling.
- Migration inventory and instructions for coordinating immutable integration updates.

### Changed

- Pin external GitHub Actions dependencies to exact commits.
- Limit coverage comment permissions and retain summaries and artifacts for read-only PR contexts.
