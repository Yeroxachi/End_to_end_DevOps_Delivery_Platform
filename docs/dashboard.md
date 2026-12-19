# Operational dashboard and alert design

This is a design. No Prometheus or Grafana server was run; only the rule syntax was validated with `promtool check rules` (1 rule found).

| Panel | Source | Threshold |
| --- | --- | --- |
| Availability by phase | probe JSON, `project_result.html` | 95% target line |
| API error ratio (5 min) | `increase(campus_api_errors_total[5m]) / clamp_min(increase(campus_api_requests_total[5m]), 1)` | alert above 5% for 1 min |
| Service health and release | `/healthz` status and version | any non-200 |
| Recovery time | detection to passing recovery probe | recorded per incident |

Alert rule: [`ops/alert-example.yml`](../ops/alert-example.yml). Limitation: the ratio rule needs traffic; with none it stays silent, so a synthetic probe or an `up` alert is also needed.
