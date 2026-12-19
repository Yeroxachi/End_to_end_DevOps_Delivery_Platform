#!/usr/bin/env bash
# Runs the container part of the lab (Steps 01, 03-09, 11) and stores raw evidence in evidence/.
# Local Docker only. Usage (project root):  bash scripts/run_lab.sh
# LOCAL_EXCEPTION=1 continues past a failed CRITICAL gate; use only with a documented, approved exception.
set -euo pipefail
cd "$(dirname "$0")/.."
export MSYS_NO_PATHCONV=1
unset APP_IMAGE DEMO_FAIL

# 0.69.3 is unaffected by the March 2026 Trivy compromise (GHSA-69fq-xp46-6x23).
TRIVY_IMAGE="aquasec/trivy:0.69.3"
PROM_IMAGE="prom/prometheus:v3.5.0"
BASE_URL="http://127.0.0.1:8080"

if command -v py >/dev/null 2>&1; then PY=(py -3.12)
elif command -v python3 >/dev/null 2>&1; then PY=(python3)
else PY=(python); fi
HOST_DIR="$(pwd -W 2>/dev/null || pwd)"

mkdir -p evidence
exec > >(tee evidence/lab-transcript.txt) 2>&1

now() { date -u +"%Y-%m-%dT%H:%M:%SZ"; }
step() { printf '\n=== %s (%s)\n' "$1" "$(now)"; }
mark() { echo "$1,$(now)" >> evidence/timeline.csv; }

trivy() {
  docker run --rm -v css6004-trivy-cache:/root/.cache -v "$HOST_DIR/evidence:/evidence" "$TRIVY_IMAGE" "$@"
}

health() { # save /healthz as {http_status, body}
  "${PY[@]}" - "$BASE_URL/healthz" "evidence/$1-health.json" <<'PYEOF'
import json, sys, urllib.request, urllib.error
try:
    with urllib.request.urlopen(sys.argv[1], timeout=2) as r:
        status, body = r.status, r.read()
except urllib.error.HTTPError as e:
    status, body = e.code, e.read()
record = {"http_status": status, "body": json.loads(body)}
open(sys.argv[2], "w", encoding="utf-8").write(json.dumps(record, indent=2) + "\n")
print(json.dumps(record))
PYEOF
}

capture() { # phase envfile
  local phase=$1 envfile=$2 cid
  docker compose --env-file "$envfile" ps | tee "evidence/$phase-ps.txt"
  cid=$(docker compose --env-file "$envfile" ps -q app)
  docker inspect "$cid" --format 'image={{.Image}} ref={{.Config.Image}} health={{.State.Health.Status}} user={{.Config.User}} readonly={{.HostConfig.ReadonlyRootfs}} capdrop={{.HostConfig.CapDrop}} secopt={{.HostConfig.SecurityOpt}}' | tee "evidence/$phase-container.txt"
  health "$phase"
  curl -s "$BASE_URL/api/status" | tee "evidence/$phase-status.json"; echo
  "${PY[@]}" scripts/probe.py --count 20 --output "evidence/$phase.json" || echo "Probe for $phase exit: $?"
  curl -s "$BASE_URL/metrics" > "evidence/$phase-metrics.txt"
  docker compose --env-file "$envfile" logs --no-color > "evidence/$phase.log"
}

step "01 Tools"
{ git --version; "${PY[@]}" --version; docker version --format 'docker client {{.Client.Version}} server {{.Server.Version}}'; docker compose version; curl --version | head -1; echo "trivy image $TRIVY_IMAGE"; } | tee evidence/tool-versions.txt
docker info >/dev/null
if [ -n "$(docker compose ps -q)" ]; then docker compose down --remove-orphans; fi
if curl -s -o /dev/null --max-time 2 "$BASE_URL/healthz"; then echo "Port 8080 is used by another service; stop it first."; exit 1; fi

step "01 Tests and configuration gate"
"${PY[@]}" -m unittest discover -s tests -v 2>&1 | tee evidence/tests.txt
"${PY[@]}" scripts/check_config.py | tee evidence/config-check.txt
docker compose config --quiet
docker compose config > evidence/compose-rendered.yml

step "03 Build release images"
git rev-parse HEAD | tee evidence/source-commit.txt
git log --oneline --decorate --graph -10 > evidence/git-history.txt
: > evidence/image-ids.txt
for v in 1.0.0 1.1.0; do
  docker build --build-arg APP_VERSION=$v -t campus-status:$v .
  echo "campus-status:$v $(docker image inspect campus-status:$v --format '{{.Id}}')" | tee -a evidence/image-ids.txt
done
docker image ls campus-status | tee evidence/image-list.txt
docker pull -q python:3.12-slim >/dev/null
docker image inspect python:3.12-slim --format '{{index .RepoDigests 0}}' | tee evidence/base-digest.txt

step "04 Scan and SBOM"
docker pull -q "$TRIVY_IMAGE" >/dev/null
docker image inspect "$TRIVY_IMAGE" --format '{{index .RepoDigests 0}}' | tee evidence/trivy-digest.txt
gate_failed=0
for v in 1.0.0 1.1.0; do
  docker image save -o "evidence/image-$v.tar" campus-status:$v
  trivy image --input "/evidence/image-$v.tar" --scanners vuln --severity HIGH,CRITICAL --format json --output "/evidence/scan-$v.json"
  trivy image --input "/evidence/image-$v.tar" --format cyclonedx --output "/evidence/sbom-$v.json"
  rc=0
  trivy image --input "/evidence/image-$v.tar" --scanners vuln --severity CRITICAL --exit-code 1 > "evidence/gate-$v.txt" 2>&1 || rc=$?
  echo "Gate for $v: $rc" | tee "evidence/gate-$v.exit"
  [ "$rc" -eq 0 ] || gate_failed=1
done
trivy version --format json > evidence/trivy-version.json
rm -f evidence/image-1.1.0.tar
mv evidence/image-1.0.0.tar evidence/stable-image.tar
if [ "$gate_failed" -eq 1 ]; then
  if [ "${LOCAL_EXCEPTION:-0}" = "1" ]; then echo "LOCAL_EXCEPTION=1: continuing for a local-only exercise." | tee evidence/exception.txt
  else echo "CRITICAL gate failed: release stopped. See evidence/gate-*.txt"; exit 1; fi
else rm -f evidence/exception.txt; fi

echo "event,utc" > evidence/timeline.csv

step "06 Stable release 1.0.0"
bash scripts/deploy.sh deploy/stable.env
capture baseline deploy/stable.env
mark baseline_verified

step "07 Candidate 1.1.0"
bash scripts/deploy.sh deploy/candidate.env
capture candidate deploy/candidate.env
mark candidate_verified

step "07 Controlled incident (DEMO_FAIL=1)"
mark injection_start
rc=0; bash scripts/deploy.sh deploy/incident.env || rc=$?
echo "Deployment exit: $rc" | tee evidence/incident-deploy-exit.txt
mark detection
capture incident deploy/incident.env
mark incident_evidence_saved

step "08 Rollback to 1.0.0"
mark rollback_start
bash scripts/deploy.sh deploy/stable.env
capture recovery deploy/stable.env
mark recovery_verified

step "09 Dashboard"
"${PY[@]}" scripts/build_report.py --input evidence --output evidence/project_result.html --source compose-lab

step "10 Validate alert rule (syntax only; no Prometheus server is run)"
docker run --rm --entrypoint promtool -v "$HOST_DIR/ops:/ops:ro" "$PROM_IMAGE" check rules /ops/alert-example.yml | tee evidence/alert-rule-check.txt

step "11 Reproducibility self-check"
docker compose --env-file deploy/stable.env down --remove-orphans
bash scripts/deploy.sh deploy/stable.env
"${PY[@]}" scripts/probe.py --count 20 --output evidence/reproduce.json
docker compose --env-file deploy/stable.env down --remove-orphans

step "DONE"
