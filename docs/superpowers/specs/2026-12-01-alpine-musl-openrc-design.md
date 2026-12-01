# Alpine (musl) support and OpenRC in install.sh — design

## Intent

Run FetchBox on Alpine Linux (musl libc, OpenRC, busybox): as a host or LXC installed by `deploy/install.sh`,
and as a Docker image. Today the release binaries are glibc-only (built on Debian 12) and the README and
`deploy/proxmox/README.md` say that Alpine is unsupported.

## Goals

- Release publishes musl binaries for x86_64 and aarch64 next to the glibc ones.
- `install.sh` installs, updates and uninstalls on Alpine with an OpenRC service, with the same options as on systemd.
- A second Docker image on Alpine (`Dockerfile.alpine`).
- Docs (README, SPEC 6.9/6.11, proxmox README) say what is supported.

## Non-goals / anti-goals

- No change to the glibc release, the DEB/RPM packages, the distroless `Dockerfile` or the systemd path of `install.sh`
  (anti-goal: any regression there).
- No `.apk` package, no Alpine Proxmox installer, no POSIX rewrite of `install.sh`.
- No self-update, no new runtime dependencies in the app.

## Approaches (chosen in conversation)

- `install.sh`: **A, keep bash** and add an init layer (systemd | OpenRC). Alpine needs `apk add bash curl` first;
  the script detects a missing bash only by the user's shell, so the README gives the exact line. Rejected B
  (POSIX rewrite): 370 lines of bashisms, cannot be tested here, risks the working systemd path.
- Docker: **A, separate `Dockerfile.alpine`**. Rejected B (replace distroless): changes the default for everyone.
- Binary: one way. Built in `rust:alpine` (dynamic musl, not fully static: Alpine has musl), asset
  `fetchbox-linux-musl-<arch>.tar.gz` + `.sha256`.

## Design

**Release (`release.yml`)**
- New job `binary-musl` (matrix x86_64 on `ubuntu-latest`, aarch64 on `ubuntu-24.04-arm`), `container: rust:alpine`,
  `apk add build-base cmake perl` (aws-lc-sys, pulled by librqbit, compiles C), `cargo build --release --locked -p server`,
  same packaging as the glibc job, artifact `binary-musl-<arch>`.
- New test job in `alpine:latest`: unpack, `fetchbox --version`, start it, `GET /api/health`.
- `release` job `needs` them; its `pattern` already globs `binary-*`.

**`install.sh`**
- Detect init: systemd if `/run/systemd/system` or `systemctl` works, else OpenRC if `rc-service` exists; else die.
- Detect libc: musl if `/etc/alpine-release` exists or `ldd --version` mentions musl; asset becomes
  `fetchbox-linux-musl-<arch>.tar.gz`. The existing `--version` run check still proves the binary works.
- Service file `/etc/init.d/fetchbox` (`openrc-run`, `supervise-daemon`, `command_user`, restart on failure, log to
  `/var/log/fetchbox.log`). It sources `/etc/fetchbox/fetchbox.env` with `set -a`, so the env file is shared in
  format with systemd. `FETCHBOX_INSTALL_METHOD=script`, `FETCHBOX_PORT` as in the unit.
- User creation with `addgroup -S` / `adduser -S -D -H` instead of `useradd`; writability test with `su -s /bin/sh`
  instead of `runuser`; setup code read from the log file instead of `journalctl`; IP via `hostname -i` fallback.
- `install`, `update` (stop, replace, start; adds the install-method line equivalent if missing), `uninstall [--purge]`
  use `rc-update add|del` and `rc-service`.
- Port < 1024: OpenRC `capabilities="^cap_net_bind_service"` if supported by the installed OpenRC; otherwise a warning.
- Refuse when an `apk` package named fetchbox exists is not needed (no apk package).

**Docker (`Dockerfile.alpine`)**
- web stage unchanged; build stage `rust:alpine` + `apk add build-base cmake perl`; runtime `alpine`, non-root user,
  same ENV, EXPOSE, VOLUME and ENTRYPOINT as `Dockerfile`. CI builds it on pull requests (no push).

**Docs**: README (OS list line 56, install section, roadmap line 360 "A static (musl) build"), SPEC 6.9 and 6.11
(assets, installers), `deploy/proxmox/README.md` ("Why Debian, not Alpine" updated), `docs/SPEC.md` structure list.

## Constraints and risks

- No Docker or Alpine on the dev machine: musl build and OpenRC script are verified only by CI and by the user on a
  real Alpine. `shellcheck` and `bash -n` run locally. I will say so plainly in the result.
- `aws-lc-sys` on musl needs a C toolchain; if cmake is not enough, fall back to adding `linux-headers`.
- mimalloc already in use; it also helps musl's slow default malloc.

## Left to the builder

Exact apk package list, exact OpenRC options for the installed OpenRC version, log rotation, job names.
