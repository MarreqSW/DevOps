# Marreq automation boundary

The audit compared Marreq main `e568ea2c`, Marreq PR #453 at `0bad2778`, and
DevOps PR #1 at `966b11c` against DevOps main `2b102153`. Both repositories are
public. Both initial PRs passed hosted CI and had no review threads at audit.
Marreq main requires PRs and has no required check names. Marreq retains its
existing production and publication environments and credentials.

| Component | Prior location | Responsibility | Decision | Final location | Rationale and consumers | Compatibility |
| --- | --- | --- | --- | --- | --- | --- |
| Rust, CSS, SPA/MCP, migrations, API contracts, Docker and coverage CI | DevOps reusable Marreq CI | Product matrix, fixtures, assertions and quality gates | KEEP_IN_MARREQ | Marreq `.github/workflows/marreq-ci.yml` | Product changes can land independently. Original trigger, layers, gates, artifacts, thresholds and cache inputs continue. | Restores top-level check names. Ordinary jobs leave DevOps uninitialized. |
| Release trigger, source authorization, selected artifacts, CI validation, publication and evidence | DevOps reusable Marreq release plus Marreq transport and Rust tools | Coordinated product release contract | KEEP_IN_MARREQ | Marreq release workflow and existing tooling | Manifest/provenance, tag policy, exact-source artifact publication and image builds depend on current Marreq code. The workflow path remains part of published evidence. | Original triggers, source checks, secret environment, build contexts and evidence paths stay valid. |
| Manual authorize and automatic post-publication deploy | DevOps nested Marreq workflows | Product environment and trigger policy | SPLIT_POLICY_AND_MECHANISM | Marreq workflows plus DevOps SSH executable | Marreq owns dispatch, GitHub ref/release gates, production environment and concurrency. DevOps owns the strict SSH transport. | Same restricted remote protocol, protected environment and lock. |
| Host deployment | Marreq `scripts/deploy_release.py` | Product evidence, persistence and schema policy mixed with generic Docker execution | SPLIT_POLICY_AND_MECHANISM | Marreq adapter and DevOps Compose, lock and HTTP tools | Marreq supplies allowed images, file paths, service order, schema policy and runtime assertions. DevOps compares running digests, validates prepared config, pulls images, updates changed services and checks health. | Same entry command and state paths. Operators must provision the pinned toolbox on the host before adopting the revised scripts. |
| Online backup and timer | Marreq `scripts/marreq-production-backup.sh`, installer | Production database and volume policy, schedule, integrity publication and retention | SPLIT_POLICY_AND_MECHANISM | Marreq backup job, DevOps verified snapshot publication | DevOps independently verifies and publishes a prepared backup. Existing cron/systemd path, products and retention stay under operator control. | Existing snapshot format, checksum filename and lock remain. |
| Coherent backup, migration, restore rehearsal and application rollback policy | Marreq migration tools, product deployment adapter and fixtures | Database-version-specific safety | KEEP_IN_MARREQ | Marreq | Application rollback reuses Compose execution after the Marreq schema gate. Database recovery uses versioned product formats and isolated rehearsal. | No automatic database restore, down migration or new production trigger. |
| API smoke, Compose scenario runners, fixtures and coverage thresholds | Marreq scripts and test tools | Product-specific assertions and environment selection | KEEP_IN_MARREQ | Marreq | DevOps supplies a bounded HTTP probe; product tests stay near the behavior they verify. Existing coverage tools already provide native aggregation. | No testing contract or assertions removed. |
| Prior Marreq workflow copies and embedded SSH step | DevOps workflows | Duplicate Marreq policy and one product-bound transport | REMOVE_REDUNDANT_IMPLEMENTATION | Product workflows and DevOps scripts listed above | Restored owning repository and one SSH transport executable. | No cross-repository workflow or action reference to maintain. |
| Local DB setup/reset/backup, Dockerfiles, self-hosting, seed and documentation tools | Marreq | Ordinary product development, runtime and installation | KEEP_IN_MARREQ | Existing locations | Normal work uses native tools without a toolbox checkout. | Same paths and flags. |
| Backup scheduler, retention and off-site credentials | Marreq production scripts | Live host operations and operator deletion policy | DEFER_WITH_JUSTIFICATION | Existing Marreq host integration | Keep existing timer and retention decisions while moving verified publication. A generalized scheduler or restore engine is unwarranted now. | No change to live host configuration. |
| Load tests, stress tooling, staging and infrastructure provisioning | No independent implementation found | Potential future mechanisms | DEFER_WITH_JUSTIFICATION | — | Current Docker scenario fixtures and dependency audits remain. | No new platform or scanner required. |

Normal product validation uses Marreq only. DevOps tests use disposable repositories,
isolated files and fake remote/container processes. Marreq has a distinct read-only
fixture job for the advanced tools. The optional gitlink is the only DevOps version
reference. Merge DevOps first. If its reviewed SHA changes on squash or rebase,
select the durable DevOps main-history commit, stage the new Marreq gitlink, verify
it and rerun Marreq CI. Host rollout and isolated deployment rehearsal are separate
from merge. Use the Marreq runbook for host-specific provisioning and rollback.
