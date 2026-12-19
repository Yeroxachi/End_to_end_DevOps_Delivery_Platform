# Campus Status runbook

**Owner / environment:** Yeroxachi; local Docker Desktop, service on `127.0.0.1:8080`.

**Required tools / versions (tested):** Git 2.45.1, Python 3.12.5, Docker 26.0.0, Compose v2.26.1, curl 8.7.1, Trivy 0.69.3 (container image). Shell: Bash (Git Bash on Windows 11).

## Before deployment
```sh
python -m unittest discover -s tests -v
python scripts/check_config.py
docker build --build-arg APP_VERSION=1.0.0 -t campus-status:1.0.0 .
docker build --build-arg APP_VERSION=1.1.0 -t campus-status:1.1.0 .
```
Scan both images and stop on CRITICAL findings (`scripts/run_lab.sh`, step 04).

## Normal deployment
```sh
bash scripts/deploy.sh deploy/candidate.env
docker compose --env-file deploy/candidate.env ps
python scripts/probe.py --count 20 --output evidence/candidate.json
```
Expected: `healthy`, probe exit 0.

## Health check and metrics
- `GET /healthz`: 200 healthy, 503 unhealthy, includes version.
- `GET /api/status`: service status and version.
- `GET /metrics`: `campus_api_requests_total`, `campus_api_errors_total` (reset when the container is replaced).
- Logs: `docker compose logs --no-color`.

## Monitoring (optional)
`bash scripts/monitoring_drill.sh` runs Prometheus on `127.0.0.1:9090` and checks that `CampusApiErrorRatioHigh` fires, then removes the containers.

## Incident decision and communications
Open an incident when the health check is unhealthy or a 20-request probe is below 95%. Record the UTC detection time, assign lead/operator/recorder, and post: impact, affected version, planned action, time of next update. Save evidence before recovery:
```sh
docker compose logs --no-color > evidence/incident.log
curl -s http://127.0.0.1:8080/metrics > evidence/incident-metrics.txt
```

## Rollback (known-good 1.0.0)
```sh
bash scripts/deploy.sh deploy/stable.env
```
Do not rebuild. Image ID of the recorded known-good release is in `templates/release_register.csv`.

## Verification
```sh
curl -i http://127.0.0.1:8080/healthz
docker inspect $(docker compose ps -q app) --format '{{.Image}}'
python scripts/probe.py --count 20 --output evidence/recovery.json
```
Recovery = version 1.0.0, healthy, image ID matches the register, new batch passes.

## Cleanup
```sh
docker compose --env-file deploy/stable.env down --remove-orphans
```

## Backup scope
Stateless service, no database. Preserve Git, image IDs, env files and evidence. Optional image archive: `docker image save -o evidence/stable-image.tar campus-status:1.0.0` (about 124 MB); restore with `docker image load -i evidence/stable-image.tar`, then deploy and verify. The archive was created in the lab run; restoring it was not tested.

## Troubleshooting
| Symptom | Action |
| --- | --- |
| Probe status 0 | No HTTP response: check container state, port and logs |
| Port 8080 in use | Identify the owner; stop only your own test service |
| Rollback still unhealthy | Check env file and unset `APP_IMAGE` / `DEMO_FAIL` in the shell |
