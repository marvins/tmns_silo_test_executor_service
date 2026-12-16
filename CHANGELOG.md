# Changelog

All notable changes to `sil-test-executor-service` are documented here.
Format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/);
versions are pre-release (`0.x`) and not yet semver-committed.

## [0.2.1] — 2026-12-15

### Added

- Per-application Helm chart under `chart/` (depends on the `silo-app`
  library chart; image tag defaults to `appVersion`) so the
  `silo-system-payload` umbrella can pin this app by version.

### Fixed

- Runtime image build passes `--trusted-host` for the HTTP Nexus index so
  `pip install` resolves internal dependencies instead of ignoring the host.

## [0.2.0] — 2026-12-15

### Added

- Four-script build chain replacing the monolithic `build.sh`:
  `scripts/build.sh` (wheel), `scripts/container_build.sh` (runtime image
  + `--version` smoke test), `scripts/publish.sh` (wheel → Nexus PyPI),
  `scripts/container_publish.sh` (image → Nexus OCI registry). Shared
  logic lives in `scripts/common.sh`.

### Changed

- Version bumped to `0.2.0` to track the `tmns-silo-types==0.2.0`
  dependency (snake-case message rename).

## [0.1.2] — 2026-11-27

### Added

- Package build provenance through `get_build_info()`, `version_details()`,
  `__version__`, Git branch/commit/dirty fields, and build date; wheel builds
  inject the generated `_build_info.py` module.

### Changed

- `--version` output now includes the package version, short Git commit,
  branch, dirty marker, and UTC build timestamp.

## [0.1.1] — 2026-11-22

### Changed

- Default CLI/container execution stays alive and idle without opening listeners or busy-waiting; SIGTERM and SIGINT stop it cleanly. Help and version flags still exit immediately.

## [0.1.0] — 2026-11-22

### Added

- Stub CLI (`sil-test-executor-service`, `python -m
  sil_test_executor_service`) with `--version`/`-h` for smoke testing.
- Container build chain (`container/` + `scripts/build.sh`): builder
  image → wheel → twine upload to Nexus PyPI → runtime image →
  `--version` smoke test → registry push.
