# Architecture and delivery flow

```mermaid
flowchart TD
  dev[Developer: branch, review, merge, tag] --> ci
  subgraph ci[GitHub Actions, disposable runner]
    t[Unit tests + config gate] --> b[Build 1.0.0 and 1.1.0] --> s[Trivy SBOM + CRITICAL gate] --> d[Compose deploy + 20-request probe] --> r[Rollback rehearsal] --> a[Evidence artifact]
  end
  ci --> appr[Local release approval]
  appr --> dep[scripts/deploy.sh + deploy/*.env]
  dep --> app[Campus Status container<br/>127.0.0.1:8080]
  app --> obs[/healthz, /api/status, /metrics, JSON logs/]
  obs --> det{Unhealthy or SLI < 95%?}
  det -- yes --> rb[Rollback: deploy/stable.env] --> ver[20-request recovery probe]
```

| Component | Role |
| --- | --- |
| `app/server.py` | Stateless HTTP service; version from `APP_VERSION`, fault switch `DEMO_FAIL` |
| `Dockerfile` | `python:3.12-slim`, non-root user 10001 |
| `compose.yaml` | Loopback-only port, read-only root, all capabilities dropped, `no-new-privileges`, health check |
| `deploy/*.env` | Declarative release intent: stable, candidate, incident |
| `scripts/probe.py` | External SLI measurement |
| `scripts/build_report.py` | Offline results dashboard |
| `ops/alert-example.yml` | Prometheus error-ratio rule, tested in a drill with `ops/compose.monitoring.yaml` (not part of the default deployment) |

## Trade-offs

- One Compose service instead of Kubernetes: reproducible on a laptop, but no redundancy and every release has a short gap.
- Image tags name releases; image IDs in the release register identify them. Tags alone are mutable.
- `python:3.12-slim` is a floating tag: the resolved digest is recorded per run; pinning it is a listed improvement.
