# CSS6004 Integrated DevOps Project — Campus Status

**Student:** Yeroxachi (individual project)
**Repository:** https://github.com/Yeroxachi/End_to_end_DevOps_Delivery_Platform, tag `v1.0.0` = `3759c7b0096dbd53cf6808e559bc5ee48bdcc646`
**Date / environment:** 2026-12-19; Windows 11, Git Bash, Python 3.12.5, Docker 26.0.0, Compose 2.26.1, Trivy 0.69.3

## 1. Architecture, requirements and constraints
Campus Status is a stateless JSON service with `/healthz`, `/api/status` and `/metrics`. The task is to release it in a tested, scanned and observable way, detect an injected failure and restore a known-good version. All work is local or on a disposable CI runner, with no real data or credentials. Diagram, components and trade-offs: [docs/architecture.md](../docs/architecture.md).

## 2. Git and CI
Work was done on `feature/lab-documentation`, merged into `main` with `--no-ff` and tagged. Review was self-review ([docs/review.md](../docs/review.md)).

The workflow [ci.yml](../.github/workflows/ci.yml) runs unit tests, the configuration gate, both image builds, an SBOM, CRITICAL gates, a disposable deployment with a 20-request probe, a failed-release/rollback rehearsal, and uploads evidence. Permissions are `contents: read`, checkout does not persist credentials, and actions are pinned to commit SHAs.

**Status:** hosted run on commit `d0adfa3` succeeded: [GitHub Actions run](https://github.com/Yeroxachi/End_to_end_DevOps_Delivery_Platform/actions/runs/50471334013). The measurements in this report come from the local run (`scripts/run_lab.sh`).

## 3. Container and environment automation
| Release | Image ID |
| --- | --- |
| 1.0.0 | `sha256:9c163e6ac0afb816c671ffacaa7ab3e267e0ec95490cb29b619e7d5693997f07` |
| 1.1.0 | `sha256:f3e3eb2a12e6e5d2d198010de735661eaf0f38e8e7505fd387ac9bd95fb075f7` |

Base image: `python@sha256:83a3d520b9b3bb2e3e81f8fec33f263e4f51c64f08673e16aba0830a2d4a5a4b`. Both releases contain the same code and differ only in `APP_VERSION`. Observed on the running containers: user 10001:10001, read-only root filesystem, `cap_drop: ALL`, `no-new-privileges`; the port is published on 127.0.0.1 only. The environment is declared in `compose.yaml` plus three env files, and one script reproduces the lab.

## 4. DevSecOps
Trivy 0.69.3, vulnerability DB updated 2026-12-19T07:05Z. The version is pinned because later images and action tags were compromised in March 2026 (CVE-2026-33634).

| Image | CRITICAL | HIGH | HIGH with a fix available | SBOM |
| --- | --- | --- | --- | --- |
| 1.0.0 | 0 | 51 | 0 | CycloneDX 1.6, 89 components |
| 1.1.0 | 0 | 51 | 0 | CycloneDX 1.6, 89 components |

The 51 entries are package/CVE pairs; they are grouped with decisions in [security_findings.csv](security_findings.csv). All are Debian base-image packages. **Decision:** both images are approved for this local exercise only and are **not** declared production-ready. The justifications are a risk assessment, not an exploitability analysis. No secrets are used or stored.

**Supply-chain improvement:** pin the base image by digest and update it through reviewed pull requests; re-scan on a schedule; sign images and attach the SBOM.

## 5. Reliability and controlled incident
SLI = HTTP 200 responses / all probe requests. SLO = at least 95% per 20-request batch. Error budget = floor(20 × 0.05) = 1 request.

| Phase | HTTP | Success | SLI | SLO |
| --- | --- | --- | --- | --- |
| Baseline 1.0.0 | 200 | 20/20 | 100% | Pass |
| Candidate 1.1.0 | 200 | 20/20 | 100% | Pass |
| Incident 1.1.0 | 503 | 0/20 | 0% | Fail |
| Recovery 1.0.0 | 200 | 20/20 | 100% | Pass |
| Combined | — | 60/80 | 75% | Fail |

Detection at 09:25:00Z, recovery verified at 09:25:27Z: about 27 s for a scripted run. Root cause: `DEMO_FAIL=1`. Full timeline and actions: [incident_postmortem.md](incident_postmortem.md).

## 6. Observability and operational readiness
Metrics and JSON logs were saved per phase (21 API requests each: 20 probes and one manual call; 21 errors only in the incident). A separate drill ran Prometheus 3.5.0 against the service: injection 09:38:05Z, condition active 09:38:41Z, alert seen firing 09:39:50Z, ratio 77%; after rollback 20/20 probes passed. The alert needs about one minute or more by design (`for: 1m`), so it is slower than the Compose health check. Resolution of the alert was not observed, because errors stay in the 5-minute window. Dashboard and alert design: [docs/dashboard.md](../docs/dashboard.md). Operations: [runbook.md](runbook.md). The service has no database, so no database backup was tested; restoring the image archive was not tested either.

## 7. Final project result
`evidence/project_result.html` shows the four phases and 75% aggregate availability. The known-good release is 1.0.0; after rollback the running image ID equalled the baseline ID. A clean redeploy passed 20/20.

## 8. Conclusions and limitations
Measured: the results above. Not demonstrated: production load, redundancy, permanent monitoring with alert delivery (no Alertmanager or Grafana), automated rollback, independent peer review. A passing scan did not prevent an outage caused by configuration, so release validation needs health checks and configuration review as well.

**Sources and acknowledgements:** course starter code and templates (lecturer's original teaching material); Docker Compose, GitHub Actions, Trivy and Prometheus documentation; GHSA-69fq-xp46-6x23. An AI assistant was used to write the lab runner script, harden the CI workflow and draft the documentation; all measurements come from runs on the author's machine.
