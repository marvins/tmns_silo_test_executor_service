# sil-test-executor-service

Terminus-SILO Test Executor Service — runs manual UI-issued subsystem
commands and automated test scripts during test events.

Currently a stub: a versioned CLI that exercises the full build chain
(wheel → Nexus PyPI → image → registry). Real service behavior lands as
the architecture matures.

## Build chain

```bash
./scripts/build.sh               # wheel
./scripts/container_build.sh     # runtime image + smoke test
./scripts/publish.sh             # wheel → Nexus PyPI
./scripts/container_publish.sh   # image → registry
```

Requires podman or docker. Credentials resolve from env vars
(`NEXUS_USER`, `NEXUS_PASSWORD`, `REGISTRY`, `NEXUS_PYPI_URL`), then
`.env` in this directory, then `~/.netrc` — see
`devops/artifactory_local/.env.example` for the variable list.
