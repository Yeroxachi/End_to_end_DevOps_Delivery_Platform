# Operational dashboard and alert design

The alert rule was tested with a live Prometheus 3.5.0 during a second, separate incident drill (`scripts/monitoring_drill.sh`): injection 09:38:05Z, condition active 09:38:41Z, alert seen firing 09:39:50Z, ratio 77%. Evidence: `evidence/monitoring/`. The dashboard panels below are still a design; no Grafana was run.

| Panel | Source | Threshold |
| --- | --- | --- |
| Availability by phase | probe JSON, `project_result.html` | 95% target line |
| API error ratio (5 min) | `increase(campus_api_errors_total[5m]) / clamp_min(increase(campus_api_requests_total[5m]), 1)` | alert above 5% for 1 min |
| Service health and release | `/healthz` status and version | any non-200 |
| Recovery time | detection to passing recovery probe | recorded per incident |

Alert rule: [`ops/alert-example.yml`](../ops/alert-example.yml). Limitation: the ratio rule needs traffic; with none it stays silent, so a synthetic probe or an `up` alert is also needed.
