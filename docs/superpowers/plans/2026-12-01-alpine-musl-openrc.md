# Alpine (musl) + OpenRC Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** FetchBox runs on Alpine: musl release binaries, OpenRC support in `deploy/install.sh`, an Alpine Docker image.

**Architecture:** New CI jobs build the same `-p server` binary in `rust:alpine`. `install.sh` stays bash and gains two detections (init: systemd|openrc, libc: glibc|musl) that switch the asset name and the service definition. `Dockerfile.alpine` mirrors `Dockerfile`.

**Tech Stack:** GitHub Actions, bash, OpenRC (`openrc-run`, `supervise-daemon`), Alpine `apk`, Docker.

**Spec:** `docs/superpowers/specs/2026-12-01-alpine-musl-openrc-design.md`

## Global Constraints

- No change to the glibc release job, DEB/RPM packaging, `Dockerfile`, or the systemd path of `install.sh` (behavior and generated unit text identical).
- `install.sh` stays bash (`#!/usr/bin/env bash`), everything inside `main()`, must pass `shellcheck -e SC1090 -e SC1091`.
- Musl asset name: `fetchbox-linux-musl-<x86_64|aarch64>.tar.gz` plus `.sha256` (same format as glibc: archive holds only `fetchbox`).
- OpenRC env file is the same `/etc/fetchbox/fetchbox.env`; service name `fetchbox`; `FETCHBOX_INSTALL_METHOD=script`; log `/var/log/fetchbox.log`.
- Docs in English, commit messages in English, no new Rust dependencies.
- Dev machine has no Docker/Alpine: only `bash -n` and `shellcheck` can run locally. Say so in the final report.

## Review Focus

- Alpine with busybox tools: `sha256sum --check --status`, `sed -i`, `install -o/-g`, `hostname -I` may differ (busybox). Test: `bash -n` + shellcheck; use only busybox-compatible flags (`sha256sum -c -s`, `hostname -i` fallback).
- Re-run `install.sh install` on an installed OpenRC host must refuse (checks `/etc/init.d/fetchbox` as well as the binary).
- `update` on OpenRC with the service stopped must leave it stopped.
- `uninstall` without `--purge` must keep `/etc/fetchbox`, data and downloads; with `--purge` remove the init script, log and `rc-update` entry.
- Host with neither systemctl nor rc-service: clear error, nothing written.
- Debian host: asset must stay the glibc one (musl detection must not misfire on glibc systems that print "musl" nowhere).

---

### Task 1: Release builds and tests the musl binary

**Files:**
- Modify: `.github/workflows/release.yml`

**Interfaces:**
- Produces: artifacts `binary-musl-x86_64` and `binary-musl-aarch64` containing `fetchbox-linux-musl-<arch>.tar.gz` and `.sha256`, published by the existing `release` job (its pattern `{binary,packages}-*` already matches `binary-musl-*`).

- [ ] **Step 1: Add job `binary-musl`** after `binary`: `needs: web`, matrix `arch`/`runner` as in `binary`, `container: rust:alpine`, steps: checkout, download `web-dist` to `web/dist`, `apk add --no-cache build-base cmake perl linux-headers`, `cargo build --release --locked -p server`, package exactly like the glibc job but with the `fetchbox-linux-musl-` prefix. `sha256sum` here is busybox: generate the `.sha256` in the format `<hash>  <file>` and keep it checkable with `sha256sum -c`.
- [ ] **Step 2: Add job `musl-test`** `needs: binary-musl`, matrix both arches/runners, `container: alpine:latest`: download the artifact, `apk add --no-cache curl`, unpack, run `./fetchbox --version`, start it in the background with `--data-dir`/`--download-dir` in `$RUNNER_TEMP`, loop up to 20 s on `curl -fsS http://127.0.0.1:8080/api/health`, fail otherwise.
- [ ] **Step 3:** Change `release.needs` to `[binary, binary-musl, musl-test, packages, package-test]`; update the header comment of the workflow to mention the musl archives.
- [ ] **Step 4: Verify locally:** `python3 -c "import yaml,sys;yaml.safe_load(open('.github/workflows/release.yml'))"` exits 0 (or `rtk` equivalent); expected: no output.
- [ ] **Step 5: Commit** `ci: build and test musl release binaries`.

### Task 2: install.sh detects libc and picks the musl asset

**Files:**
- Modify: `deploy/install.sh` (`asset_name`, `download_binary`)

**Interfaces:**
- Produces: `is_musl() -> exit 0 if musl` (true when `/etc/alpine-release` exists, or `ldd --version 2>&1` contains `musl`); `asset_name` echoes `fetchbox-linux-musl-<arch>.tar.gz` when `is_musl`, else the existing glibc name. Checksum check uses `sha256sum -c -s` (works with GNU and busybox).

- [ ] **Step 1:** Implement `is_musl` and extend `asset_name` as above. `FETCHBOX_LIBC=musl|glibc` env var overrides detection (for tests and odd systems).
- [ ] **Step 2:** Replace `sha256sum --check --status` with `sha256sum -c -s`.
- [ ] **Step 3: Verify:** `bash -n deploy/install.sh` and `shellcheck -e SC1090 -e SC1091 deploy/install.sh` pass. Then source-test the function: `FETCHBOX_LIBC=musl bash -c 'eval "$(sed -n "/is_musl() {/,/^  }/p;/asset_name() {/,/^  }/p" deploy/install.sh)"; asset_name'` prints a `musl` name on this arch (Darwin `uname -m` is arm64 → `fetchbox-linux-musl-aarch64.tar.gz`); with `FETCHBOX_LIBC=glibc` prints the old name.
- [ ] **Step 4: Commit** `feat(install): pick the musl release asset on musl systems`.

### Task 3: install.sh init layer and OpenRC service

**Files:**
- Modify: `deploy/install.sh`

**Interfaces:**
- Consumes: `is_musl`/`asset_name` (Task 2).
- Produces: variable `init` (`systemd` | `openrc`) set by `detect_init`; functions `write_service`, `service_enable_start`, `service_stop`, `service_start`, `service_is_active`, `service_remove`, `make_user`, `can_write`, `get_setup_code`, `host_ip`. Each branches on `$init`; the `systemd` branches keep the current commands and `write_unit` text byte-for-byte.

- [ ] **Step 1: `detect_init`:** systemd if `command -v systemctl` and `/run/systemd/system` exists, or `systemctl` exists (as today, the "not running" check for `--no-start` stays); else openrc if `command -v rc-service`; else `die "neither systemd nor OpenRC found"`. Replace the unconditional `systemctl` requirement. Update the usage text and header comment to mention OpenRC and `bash`.
- [ ] **Step 2: `write_openrc_script`** writes `/etc/init.d/fetchbox` (mode 0755), content: `#!/sbin/openrc-run`, `description`, `supervisor=supervise-daemon`, `command=${BIN}`, `command_args="--data-dir ${DATA_DIR} --download-dir ${download_dir}"`, `command_user="${svc_user}:${svc_group}"`, `output_log=/var/log/fetchbox.log`, `error_log=/var/log/fetchbox.log`, `respawn_delay=3`, `depend() { need net; after firewall }`, and a `start_pre()` that does `set -a; export FETCHBOX_INSTALL_METHOD=script FETCHBOX_PORT=${port}; [ -r ${ENV_FILE} ] && . ${ENV_FILE}; set +a` (env file overrides the port as with `EnvironmentFile`), creates the log file owned by the service user. If `rc-service --version`/OpenRC supports it, add `capabilities="^cap_net_bind_service"`; otherwise skip and print a warning when `port < 1024`.
- [ ] **Step 3: Replace systemd-only code with the helpers:** user creation (`addgroup -S fetchbox; adduser -S -D -H -h $DATA_DIR -s /sbin/nologin -G fetchbox fetchbox` when `useradd` absent, `useradd` as today otherwise), writability test (`runuser -u` if present, else `su -s /bin/sh "$svc_user" -c 'test -w ...'`), setup code (journalctl for systemd; `grep -o 'setup code [A-Z0-9]\{8\}' /var/log/fetchbox.log | tail -n1` for OpenRC), IP (`hostname -I` → fallback `hostname -i`), "already installed" check includes `/etc/init.d/fetchbox`, enable/start (`rc-update add fetchbox default` + `rc-service fetchbox start`), stop/start/is-active (`rc-service fetchbox status`), `--no-start` message, final hint lines (log path instead of journalctl).
- [ ] **Step 4: update/uninstall:** `update` on OpenRC: stop if started, replace binary, start only if it was active; the install-method `sed` repair applies to the systemd unit only. `uninstall`: `rc-service fetchbox stop`, `rc-update del fetchbox default`, remove `/etc/init.d/fetchbox`; `--purge` also removes `/var/log/fetchbox.log` and the user via `deluser` when `userdel` is absent. The existing unit_user logic reads `command_user=` on OpenRC.
- [ ] **Step 5: Regression check of the systemd path:** extract `write_unit` output before and after (run the function with fake vars through `bash -c`) and `diff` them: identical. Run `bash -n` and `shellcheck -e SC1090 -e SC1091 deploy/install.sh`: both clean.
- [ ] **Step 6: Verify OpenRC logic with stubs:** write a throwaway script in the scratchpad that puts fake `rc-service`, `rc-update`, `systemctl`-less PATH, runs `detect_init` and `write_openrc_script` against a temp root (override `INIT_DIR`/paths via env if needed) and checks the generated file passes `sh -n` and contains `command_user`, `supervise-daemon`, `FETCHBOX_PORT`. Expected: all greps match.
- [ ] **Step 7: Commit** `feat(install): OpenRC service support for Alpine`.

### Task 4: Alpine Docker image and CI build

**Files:**
- Create: `Dockerfile.alpine`
- Modify: `.github/workflows/ci.yml`

- [ ] **Step 1: Create `Dockerfile.alpine`:** stage `web` identical to `Dockerfile` (use `node:22-alpine`), stage `build` from `rust:alpine` with `apk add --no-cache build-base cmake perl linux-headers`, same COPY lines and `cargo build --release -p server`; stage runtime `FROM alpine:3`, `apk add --no-cache ca-certificates`? (rustls uses bundled `webpki-roots`: skip), create user `fetchbox` (uid 65532 to match distroless nonroot, `adduser -S -D -H -u 65532`), `COPY` binary, same `ENV FETCHBOX_INSTALL_METHOD=docker`, `ENV FETCHBOX_PORT=80`, `EXPOSE`, `VOLUME`, `USER 65532`, same `ENTRYPOINT`. Pre-create `/data` and `/downloads` owned by that user so named volumes inherit ownership.
- [ ] **Step 2: ci.yml:** add job `docker-alpine` (`ubuntu-latest`): checkout, `docker build -f Dockerfile.alpine -t fetchbox:alpine-ci .`, then `docker run -d -p 8080:80 fetchbox:alpine-ci`, wait up to 20 s on `curl -fsS localhost:8080/api/health`, fail otherwise. Also add `deploy/install.sh` already covered by the existing shellcheck step: no change.
- [ ] **Step 3: Verify locally:** YAML parses (as in Task 1); `.dockerignore` does not exclude `Dockerfile.alpine`-needed paths (read it and confirm).
- [ ] **Step 4: Commit** `feat(docker): Alpine image`.

### Task 5: Documentation

**Files:**
- Modify: `README.md` (line ~56 OS list, install-script section ~145-166, roadmap line ~360, files table ~374), `deploy/proxmox/README.md` ("Why Debian, not Alpine"), `docs/SPEC.md` (sections 5 tree, 6.9 release assets, 6.11 installers)

- [ ] **Step 1: README:** remove musl from the unsupported list and say Alpine (musl) is supported via `install.sh` (OpenRC) and `Dockerfile.alpine`; the Alpine one-liner is `apk add --no-cache bash curl && curl -fsSL .../install.sh | bash` (as root, no sudo); mention log path `/var/log/fetchbox.log` and `rc-service fetchbox restart`; state that the script needs systemd or OpenRC; drop the "A static (musl) build" roadmap item; add `Dockerfile.alpine` to the files table; note the "not tested on a real system" caveat only if still true at the end.
- [ ] **Step 2: proxmox README:** rewrite "Why Debian, not Alpine": the container stays Debian; Alpine hosts use `install.sh`; no Alpine Proxmox installer.
- [ ] **Step 3: SPEC:** 6.9 release assets add the musl archives; 6.11 installers add OpenRC, the Alpine image and the CI jobs; section 5 lists `Dockerfile.alpine`.
- [ ] **Step 4: Verify:** `grep -n "musl\|Alpine" README.md deploy/proxmox/README.md docs/SPEC.md` shows no leftover "not supported" claims.
- [ ] **Step 5: Commit** `docs: Alpine and OpenRC support`.

### Task 6: Final check

- [ ] **Step 1:** `shellcheck -e SC1090 -e SC1091 deploy/install.sh deploy/proxmox/ct/*.sh deploy/proxmox/install/*.sh packaging/*.sh packaging/scripts/*.sh` clean; `cargo check --workspace` still passes (no Rust change, sanity).
- [ ] **Step 2:** Report to the user what was verified locally and what only CI or a real Alpine can prove (musl build, OpenRC script, Docker image).

---

Self-review: spec coverage — release (T1), libc detect (T2), init layer/OpenRC (T3), Docker (T4), docs (T5). Names consistent: `is_musl`, `asset_name`, `detect_init`, `$init`.
