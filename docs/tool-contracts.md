# Operational tool contracts

Run the Bash tools directly from the pinned checkout on a Linux workstation,
runner, or host. Use Bash, jq, GNU coreutils, util-linux flock, Docker Compose v2,
curl and OpenSSH as indicated below. Supply trusted configuration and explicit
targets. Use the product's own authorization, validation, and recovery policies.

## Selective Compose deployment

`scripts/compose-deploy.sh plan` reads one JSON object from standard input.
The fields are:

- `project`, the explicit Docker Compose project name.
- `compose_files`, the ordered absolute paths to at least one existing base file
  and then the writable release override.
- `services`, an ordered array of objects with `name` and `image` fields. Images
  must use full SHA-256 references. The caller chooses service order and digests.

Plan uses Docker inspection to print the JSON array of services needing updates.
A missing, stopped, unhealthy, or digest-mismatched service is selected. It does
not write an override, pull an image or start a container.

`scripts/compose-deploy.sh apply` takes the same object plus an `expected` array
from plan and an `override` object. The latter contains the existing or
explicitly retained override, parsed by the caller if it uses legacy YAML.
Hold a caller-owned operation lock across preflight, approval, apply and state
recording. Apply rechecks the plan, preserves unrelated override fields, checks
the resolved Compose images and pulls every changed image before writing the
override atomically. Updates run one service at a time, with builds and
dependency recreation disabled. Each must pass Compose readiness and digest
verification. A failure identifies the failed service and lists services
already verified. A partial update leaves the desired override in place for
diagnosis and an explicit retry. The product records installed state only
after its own runtime and persistence checks.

The tool manages application services submitted by the caller. Application
rollback uses the same engine with separately approved retained digests.
Database compatibility, restoration and rollback eligibility belong to the
caller. No database recovery command is exposed by this tool.

## SSH handoff

`scripts/ssh-deploy.sh {deploy|rollback} RELEASE {true|false}` transmits the
requested command to a restricted SSH identity. The caller supplies
`DEPLOY_SSH_HOST`, `DEPLOY_SSH_USER`, optional `DEPLOY_SSH_PORT`,
`DEPLOY_SSH_KNOWN_HOSTS` and `DEPLOY_SSH_PRIVATE_KEY`. The last two are written
into temporary private files and removed on exit. SSH checks the supplied host
keys and disables agent and port forwarding. A true dry-run flag sends
`--dry-run`. The remote adapter defines its read-only planning behavior.

## Shared lock and health checks

`scripts/operation-lock.sh ABSOLUTE_LOCK_PATH COMMAND ...` holds one exclusive
nonblocking lock for the command. Callers with a trusted already-open regular
file can use `--fd NUMBER`, keeping that descriptor open for the full operation.
The tool reports unsuccessful lock acquisition with exit 75. Deploy and backup
must use the same file on a host. The caller controls lock-file ownership.

`scripts/http-check.sh URL EXPECTED_STATUS` checks a specific HTTP(S) endpoint
with a 15-second timeout, normal TLS verification and redirects disabled. It
returns an error for a mismatched status or failed request.

## Backup publication

`scripts/publish-backup.sh STAGING DESTINATION` accepts a prepared staging
directory containing regular files and subdirectories. It writes and verifies
`SHA256SUMS`, restricts access and publishes to a new sibling directory.
It refuses symlinks, empty backups, and existing destinations. The caller owns
data collection, readiness, retention, off-site policy and any restore. Hold
the caller's shared operations lock while collecting and publishing the
snapshot. The checksum manifest can be verified with `sha256sum -c SHA256SUMS`
inside the published snapshot.

The tools use exit 2 for invalid command-line usage and return nonzero on
failed operations. SSH also propagates the remote exit status.

## Atomic file publication

`scripts/publish-file.sh ABSOLUTE_DESTINATION OCTAL_MODE` reads bytes on stdin.
The parent must exist and be trusted by the operator. An existing destination
must be a caller-owned regular file. The tool creates a temporary sibling,
writes it privately, applies the requested mode, then renames it into place.
It rejects modes that permit writes by other users. A failed read, chmod or
rename returns nonzero and leaves an existing file in place. The caller chooses
the file format and holds any necessary operation lock.

## Dated snapshot retention

`scripts/backup-retention.sh {plan|prune} ROOT PREFIX- KEEP_DAILY KEEP_WEEKLY METADATA_FILE`
works on a private caller-owned backup root. Snapshot names combine the prefix
with `YYYYMMDDTHHMMSS±HHMM`. A snapshot must contain a nonempty regular
`SHA256SUMS` and the named regular metadata file. Keep the newest daily count
by directory mtime, then the newest remaining snapshot per ISO week up to the
weekly limit. The tool prints candidate basenames. Plan leaves the filesystem
untouched. Prune deletes only eligible selected snapshots on the root
filesystem and stops if a removal fails. The caller must hold the same lock
used to collect and publish backups. Review plan against disposable data.


## Marreq release and contract commands

The product checkout supplies the authoritative version registry, changelogs,
impact map, Git history, OpenAPI source, compatibility metadata and product
fixtures. Both CLIs support `--repo PATH`. Use absolute evidence and output
paths when invoking them from a different directory. Set
`MARREQ_OPENAPI_BUNDLER` to the absolute path of this checkout's bundler when
running the contract binary independently of the tree where it was built.
Offline verification of retained JSON bundles does not invoke that bundler.

The product's authorized release job runs `scripts/coordinated-release.sh`
with `plan` or `publish`, from the Marreq root. The workflow supplies an
authorized candidate SHA, annotated tag, work directory and job credentials.
Published evidence keeps the Marreq workflow identity and existing schemas.
Both jobs use the same DevOps gitlink from the candidate. Verify locally with
the disposable GitHub and registry fixtures from Marreq.
