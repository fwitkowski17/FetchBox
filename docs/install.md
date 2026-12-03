# Install and update

| Method | Good for | |
| --- | --- | --- |
| 🐳 [Docker Compose](#docker-compose) | any machine with Docker | builds the image from this repository |
| 🖥️ [Proxmox LXC](install.md#proxmox-lxc) | a Proxmox VE host | one command, optional host folder for the downloads (installs the DEB) |
| 📦 [DEB / RPM package](#deb--rpm-package) | Debian, Ubuntu, Raspberry Pi OS, Fedora | a package with a systemd service, x86_64 and ARM |
| 🐧 [Linux host (systemd)](#linux-host-systemd-or-openrc) | any other Linux box with systemd | one command: installs the binary as a service |
| 🧱 [Release binary](#release-binary) | any Linux box | one file, run it yourself |
| 🛠️ [From source](#from-source) | development | Rust and Node.js |

## Docker Compose

```bash
git clone https://github.com/fwitkowski17/FetchBox.git fetchbox
cd fetchbox
docker compose up -d --build
docker compose logs fetchbox     # the line with the one-time "setup code"
```

Open <http://localhost:8080> and create your account with the setup code ([details](configuration.md#signing-in)). The database goes to `./data` and the downloads to `./downloads`; change the `volumes:` in `docker-compose.yml` to put the downloads elsewhere (for example `/mnt/nas/downloads:/downloads`). Inside the container FetchBox listens on port **80**, and the compose file publishes it as **8080** on the host. For another port on the host put `FETCHBOX_HTTP_PORT=9000` in a `.env` file next to `docker-compose.yml`; `FETCHBOX_PORT` (default `80`) changes the port inside, and the mapping follows it. Running the image without compose, map the container's port 80: `docker run -p 8080:80 ...` (older versions of the image listened on 8080 inside). The image is Debian 13 based and runs as the unprivileged user 65532 without a shell, so give it the two folders before the first start (otherwise Docker creates them for root and FetchBox cannot write to them):

```bash
mkdir -p data downloads && sudo chown 65532:65532 data downloads
```

## Proxmox LXC

On the Proxmox host, in the style of the [community-scripts](https://github.com/community-scripts/ProxmoxVE):

```bash
export COMMUNITY_SCRIPTS_URL=https://raw.githubusercontent.com/fwitkowski17/FetchBox/main/deploy/proxmox
bash -c "$(curl -fsSL $COMMUNITY_SCRIPTS_URL/ct/fetchbox.sh)"
```

It creates a small Debian 13 container (the web interface is on port **80**, so the address is just `http://<ip>`), installs the `.deb` package from the latest [release](https://github.com/fwitkowski17/FetchBox/releases) and can bind-mount a directory of the host as `/downloads`. See [deploy/proxmox/README.md](../deploy/proxmox/README.md) for the options, the permissions of the mapped folder and updating.

## DEB / RPM package

Every [release](https://github.com/fwitkowski17/FetchBox/releases) has a `.deb` (`amd64`, `arm64`) and an `.rpm` (`x86_64`, `aarch64`). Installing one adds the program, a systemd service that starts at boot, the `fetchbox` user and the settings file, and starts it:

```bash
# Debian, Ubuntu, Raspberry Pi OS
url="$(curl -fsSL https://api.github.com/repos/fwitkowski17/FetchBox/releases/latest | grep -o "\"browser_download_url\": *\"[^\"]*_$(dpkg --print-architecture)\.deb\"" | cut -d'"' -f4)"
curl -fsSLO "$url" && sudo apt install "./$(basename "$url")"

# Fedora and other RPM systems (glibc 2.36 or newer; RHEL 9 is too old)
url="$(curl -fsSL https://api.github.com/repos/fwitkowski17/FetchBox/releases/latest | grep -o "\"browser_download_url\": *\"[^\"]*\.$(uname -m)\.rpm\"" | cut -d'"' -f4)"
curl -fsSLO "$url" && sudo dnf install "./$(basename "$url")"
```

(Or download the file from the Releases page and give it to `apt install` / `dnf install`. Each file has a `.sha256` next to it.) The installation prints the port (**8080**; change it with `FETCHBOX_PORT` in `/etc/fetchbox/fetchbox.env`, then `systemctl restart fetchbox`: the service may listen on a port below 1024, such as 80, without being root) and the one-time **setup code** for creating the account (later: `journalctl -u fetchbox | grep 'setup code'`).

| What | Where |
| --- | --- |
| program | `/usr/bin/fetchbox` |
| service | `systemctl status fetchbox`, logs: `journalctl -u fetchbox -f` |
| settings | `/etc/fetchbox/fetchbox.env` (`FETCHBOX_PASSWORD`, `FETCHBOX_PORT`, `FETCHBOX_DOWNLOAD_DIR`...), then `systemctl restart fetchbox`; an upgrade keeps your edits |
| database | `/var/lib/fetchbox` |
| downloads | `/var/lib/fetchbox/downloads`, or the folder you set as `FETCHBOX_DOWNLOAD_DIR` (it must be writable for the user `fetchbox`) |

To update, install the newer file the same way (the service is restarted).

> [!NOTE]
> `apt` and `dnf` do not know about GitHub releases, so `apt upgrade` does not update FetchBox.

Removing the package (`apt remove fetchbox`, `dnf remove fetchbox`) stops the service but keeps the database, the downloads and the user; delete `/var/lib/fetchbox` (and `apt purge` removes the settings) to wipe it. The packages are tested on Debian 12 and Fedora on both CPUs by the release workflow.

## Linux host (systemd or OpenRC)

```bash
curl -fsSL https://raw.githubusercontent.com/fwitkowski17/FetchBox/main/deploy/install.sh | sudo bash
```

The script downloads the latest [release](https://github.com/fwitkowski17/FetchBox/releases) for your CPU (x86_64 or aarch64), checks its checksum, creates a `fetchbox` user, writes `/etc/systemd/system/fetchbox.service` (OpenRC: `/etc/init.d/fetchbox`), starts the service and prints the address and the one-time setup code. Nothing is compiled. Options go after `bash -s --`, for example `... | sudo bash -s -- install --port 9000 --download-dir /mnt/nas/downloads`; `--user NAME` runs the service as an existing user (the owner of a NAS folder) and `--version X.Y.Z` picks a release.

| What | Where |
| --- | --- |
| program | `/usr/local/bin/fetchbox` |
| settings (`FETCHBOX_PASSWORD`, `FETCHBOX_LOG_ACTIVITY`...) | `/etc/fetchbox/fetchbox.env`, then `systemctl restart fetchbox` |
| database | `/var/lib/fetchbox` |
| downloads | `/var/lib/fetchbox/downloads` unless `--download-dir` says otherwise |
| logs | `journalctl -u fetchbox -f` (OpenRC: `/var/log/fetchbox.log`) |

Download the script first (`curl -fsSLO .../deploy/install.sh`) if you want to read it before running it. Later:

```bash
sudo ./install.sh update               # new program, the same database, settings and unit
sudo ./install.sh uninstall            # removes the service and the program, keeps data and downloads
sudo ./install.sh uninstall --purge    # also the database, the settings and the service user (never the downloads)
```

It needs root, `bash`, systemd or OpenRC, `curl` or `wget`, `tar` and `sha256sum`; `./install.sh help` lists everything.

### Alpine (musl, OpenRC)

Alpine has no `bash` or `curl` by default, so add them first and run the script as root (there is no `sudo`):

```sh
apk add --no-cache bash curl
curl -fsSL https://raw.githubusercontent.com/fwitkowski17/FetchBox/main/deploy/install.sh | bash
```

The script notices Alpine and installs the musl build (`fetchbox-linux-musl-<cpu>.tar.gz`) and an OpenRC service: `rc-service fetchbox restart`, logs in `/var/log/fetchbox.log`, settings in `/etc/fetchbox/fetchbox.env` like on systemd. A port below 1024 needs OpenRC 0.45 or newer. There is also an Alpine-based Docker image: `docker build -f Dockerfile.alpine -t fetchbox:alpine .` (same volumes, port and settings as the default image). The musl build is made and started on Alpine by the release workflow and CI; the OpenRC part of the install script has not been tested on a real Alpine system yet.

## Release binary

Download `fetchbox-linux-x86_64.tar.gz` (or `-aarch64`) from the [Releases](https://github.com/fwitkowski17/FetchBox/releases) page, unpack it and run:

```bash
./fetchbox --data-dir ./data --download-dir ./downloads --port 8080
```

The web app is inside the binary. It needs Debian 12 or newer, Ubuntu 22.04 or newer, or another Linux with a glibc that old. To keep it running, use the package or the installer above (they write the systemd unit for you).

## From source

You need the Rust toolchain (version pinned by `rust-toolchain.toml`), Node.js 22 and a C compiler (`gcc` or `clang`, which the BitTorrent engine's cryptography needs; `build-essential` on Debian and Ubuntu):

```bash
./scripts/build.sh     # builds the web app, then target/release/fetchbox
```

## Updating

FetchBox looks at the GitHub releases now and then (only a request for the list of releases is sent; **Settings > About** switches it off) and tells you in the app when there is a newer version, with the changes since yours and these steps. Pre-releases (`0.7.0-rc.1`) are left out unless you switch on *Also announce pre-releases* in the same card:

- **Docker Compose**: `git pull && docker compose up -d --build fetchbox`
- **Proxmox LXC**: run `update` in the container's console
- **DEB / RPM package**: install the newer file (`apt install ./fetchbox_<version>_<arch>.deb`, `dnf install ./fetchbox-<version>-1.<arch>.rpm`)
- **Linux host script**: `sudo ./install.sh update`
- **Release binary**: replace the file and restart it
- **From source**: `git pull && ./scripts/build.sh`

Your data stays and unfinished downloads continue after the restart.

> [!NOTE]
> The app does not update itself (inside a container that is neither possible nor safe). The update commands of the installers (`update` in the Proxmox container, `install.sh update` without `--version`) install only stable versions; to try a pre-release, install it from its release page (`install.sh update --version 0.7.0-rc.1` also works).
