#!/usr/bin/env bash
# Shows the Prometheus alert firing during the controlled incident. Local Docker only.
# Needs the images built by scripts/run_lab.sh. Usage: bash scripts/monitoring_drill.sh
set -euo pipefail
cd "$(dirname "$0")/.."
unset APP_IMAGE DEMO_FAIL
PROM="http://127.0.0.1:9090"
APP="http://127.0.0.1:8080/api/status"
OUT=evidence/monitoring
mkdir -p "$OUT"
exec > >(tee "$OUT/drill-transcript.txt") 2>&1

now() { date -u +"%Y-%m-%dT%H:%M:%SZ"; }
mon() { docker compose -f compose.yaml -f ops/compose.monitoring.yaml --env-file deploy/stable.env "$@"; }
traffic() { for _ in $(seq 1 "$1"); do curl -s -o /dev/null --max-time 2 "$APP" || true; sleep 0.5; done; }
alerts() { curl -s --max-time 5 "$PROM/api/v1/alerts"; }

cleanup() { mon down --remove-orphans || true; }
trap cleanup EXIT

echo "stable_start $(now)"
bash scripts/deploy.sh deploy/stable.env
mon up -d prometheus
for _ in $(seq 1 30); do curl -s -o /dev/null "$PROM/-/ready" && break; sleep 2; done
traffic 40
alerts > "$OUT/alerts-before.json"; cat "$OUT/alerts-before.json"; echo

echo "injection_start $(now)"
bash scripts/deploy.sh deploy/incident.env || echo "Deployment failed as expected"
fired=0
for _ in $(seq 1 30); do
  traffic 20
  alerts > "$OUT/alerts-incident.json"
  if grep -q '"state":"firing"' "$OUT/alerts-incident.json"; then fired=1; break; fi
  echo "waiting for alert $(now)"
done
if [ "$fired" -ne 1 ]; then echo "Alert did not fire"; exit 1; fi
echo "alert_firing $(now)"
cat "$OUT/alerts-incident.json"; echo
curl -s "$PROM/api/v1/targets" > "$OUT/targets.json"
echo "Alert is visible at $PROM/alerts - take a screenshot now (60 seconds)."
traffic 100

echo "rollback_start $(now)"
bash scripts/deploy.sh deploy/stable.env
python_cmd=python; command -v py >/dev/null 2>&1 && python_cmd="py -3.12"
$python_cmd scripts/probe.py --count 20 --output "$OUT/recovery.json"
echo "recovery_verified $(now)"
echo "The alert stays active until the errors leave its 5 minute window."
echo "DONE"
