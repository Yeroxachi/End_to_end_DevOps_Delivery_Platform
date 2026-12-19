# CSS6004 — Campus Status DevOps Project

**Team:** Yeroxachi (individual project)
**Project owner:** Yeroxachi

## Architecture
Git branch and merge → GitHub Actions (tests, config gate, image build, Trivy gate, disposable deployment and rollback rehearsal) → Docker Compose release on `127.0.0.1:8080` → `/healthz`, `/api/status`, `/metrics` and JSON logs → rollback to 1.0.0 when the service is unhealthy or availability drops below 95%.
Details: [docs/architecture.md](docs/architecture.md). Operations: [templates/runbook.md](templates/runbook.md).

## Run the whole container lab
With Docker running, from the project root (Linux, macOS, WSL2 or Git Bash):
```sh
bash scripts/run_lab.sh
```
Raw evidence is written to `evidence/` (not committed).
Campus Status is an original, stateless, dependency-free Python training service. All failure injection is confined to this local exercise; never target a production service.

Extract the archive and open the supplied Word instructions. Use Bash on Linux/macOS or WSL2 with approved Docker integration. Install Git, Python 3.12, Docker with Compose v2, curl, and Trivy separately. A GitHub repository is optional if the instructor approves local CI evidence. Do not use production credentials.

From this directory:
```sh
python -m unittest discover -s tests -v
python scripts/check_config.py
docker build --build-arg APP_VERSION=1.0.0 -t campus-status:1.0.0 .
docker build --build-arg APP_VERSION=1.1.0 -t campus-status:1.1.0 .
bash scripts/deploy.sh deploy/stable.env
python scripts/probe.py --output evidence/baseline.json
```
Read the Word guide for security scanning, approved release, deliberate failure, rollback, and submission. The two images contain the same training code; their build-time version differs. The incident is injected only by the explicit DEMO_FAIL=1 configuration. All requests are local. The supplied expected outcomes are not student-generated evidence.

References: https://docs.docker.com/compose/ ; https://docs.github.com/en/actions ; https://trivy.dev/ ; https://prometheus.io/docs/

## Quick application proof (no Docker required)
Run from the project directory:
```sh
python -m scripts.local_demo --output evidence/local_demo
python scripts/build_report.py --input evidence/local_demo --output evidence/local_demo/project_result.html --source local-demo
```
Open the HTML locally. This is actual Python HTTP evidence, not a substitute for container/CI/scanner execution. The main Word instructions lead through the full Compose workflow to create your own final dashboard.
