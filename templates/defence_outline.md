# Defence: 7 slides and question notes

Slides: `docs/defence.pptx`.

## Likely questions
- **Which checks stop a release, and how do you know they ran?** Unit tests, config gate, CRITICAL scan exit code, health wait. Logs and reports are in `evidence/` (`gate-*.exit`, `tests.txt`).
- **Why is a tag weaker than a digest?** A tag can be moved to other content; a digest or image ID identifies exact content. A rebuild can give a different ID because the base image or build metadata changes.
- **Health check, SLI, SLO?** A health check is one yes/no signal; an SLI is a measured ratio; an SLO is the target for it.
- **Why did the candidate work and then fail?** Same image; only `DEMO_FAIL` changed from 0 to 1.
- **How was rollback proven?** Version 1.0.0, healthy, running image ID equal to baseline, 20/20.
- **What needs strengthening in production?** Digest pinning, signing, several instances, automated rollback, real monitoring and alerting, review protection, TLS and a production server.
