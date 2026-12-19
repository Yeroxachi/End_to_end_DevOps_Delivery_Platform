# Blameless incident review

**Incident ID / date / responders:** CS-001, 2026-12-19. Single-person team: Yeroxachi held the incident lead, operator and recorder roles. The exercise was executed by `scripts/run_lab.sh`.

**Impact (observed):** `/api/status` returned HTTP 503 for all 20 probe requests (availability 0%, target 95%). `/healthz` returned 503 and Compose reported the container `unhealthy`. Local lab only; no real users.

**Detection and first alert (UTC):** 2026-12-19T09:25:00Z, when `docker compose up --wait` returned exit 1 because the health check failed. No automated alerting was running during this incident; the alert rule was tested later in a separate drill (`evidence/monitoring/`).

**Release/configuration involved:** `campus-status:1.1.0` with `deploy/incident.env` (`DEMO_FAIL=1`).

**Status update at detection:** "Campus Status 1.1.0 is unhealthy and returns 503 on all API calls. Rolling back to 1.0.0; next update after the recovery probe."

## Timeline (UTC)
| Time | Event |
| --- | --- |
| 09:24:08 | Baseline 1.0.0 verified, 20/20 |
| 09:24:31 | Candidate 1.1.0 verified, 20/20 |
| 09:24:32 | Fault injection deployment started |
| 09:25:00 | Detection: health check unhealthy |
| 09:25:04 | Incident probe: 0/20, HTTP 503 |
| 09:25:05 | Evidence saved; rollback started |
| 09:25:27 | Recovery probe passed, 20/20 on 1.0.0 |

## Root cause and contributing factors
`DEMO_FAIL=1` in the deployment configuration makes the application return 503. Evidence: `deploy/incident.env` differs from `deploy/candidate.env` only in this value; the startup log line reads `"version": "1.1.0", "demo_fail": true`; the same image ID was healthy minutes earlier with `DEMO_FAIL=0`.

Contributing factors: a fault switch can be set through an ordinary environment file with no review step, and nothing checks the flag value before deployment.

## Recovery and verification
Redeployed `deploy/stable.env` without rebuilding. The running image ID equals the baseline image ID (`sha256:9c163e6a...`), health is 200 with version 1.0.0, and 20/20 probes succeeded.

**Observed elapsed time (detection to recovery):** about 27 seconds (09:25:00 to 09:25:27). The run was scripted, so it contains no human diagnosis or decision time and is not a realistic MTTR.

**Error budget used:** the incident batch had 20 failures against a budget of 1. Across four batches: 60/80 = 75%, 20 failures against 4 allowed (5 times the budget).

## Why the security scan did not catch this
Trivy compares installed packages with known vulnerabilities. It does not evaluate runtime configuration or application behaviour, so the same image passes the gate and still fails with `DEMO_FAIL=1`.

## Action items
| Owner | Action | Due | Verification |
| --- | --- | --- | --- |
| Yeroxachi | Add a configuration check that rejects `DEMO_FAIL=1` in release env files (except the drill file) | 2026-12-26 | Check fails on a modified `candidate.env` |
| Yeroxachi | Require review for changes in `deploy/` (branch protection) | 2026-12-26 | Direct push to `main` is refused |
| Yeroxachi | Roll back automatically when `deploy.sh` health wait fails | 2027-01-09 | Drill restores 1.0.0 without manual command |
| Yeroxachi | Run Prometheus with the alert rule and test that it fires (done 2026-12-19) | 2027-01-09 | Fired in the drill, `evidence/monitoring/alerts-incident.json` |
| Yeroxachi | Deliver the alert through Alertmanager | 2027-01-09 | Notification received during a drill |

## Limitations and evidence
One host, one instance, 20 sequential requests per batch. Evidence: `evidence/incident*`, `evidence/recovery*`, `evidence/timeline.csv`.
