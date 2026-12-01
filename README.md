# FetchBox

[![CI](https://github.com/fwitkowski17/FetchBox/actions/workflows/ci.yml/badge.svg)](https://github.com/fwitkowski17/FetchBox/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/fwitkowski17/FetchBox?include_prereleases&sort=semver)](https://github.com/fwitkowski17/FetchBox/releases)

A small, self-hosted download manager for a homelab, controlled from a web interface on a desktop or a phone. One Rust binary serves the API and the embedded web app, keeps a queue, and carries on when your browser is closed. No database server, no Node.js at runtime.

## ✨ Features

- 🌍 **HTTP, HTTPS, FTP, FTPS and SFTP**: one list, queue and set of limits for all of them, with logins for the servers that need one. [Details](docs/sources.md).
- 🧲 **Torrents**: magnet links and `.torrent` files on a page of their own, with the statuses of a BitTorrent client (fetching metadata, checking files, connecting to peers, downloading, sending...) and, at the bottom of the page, the details of the torrent you click: peers with their speeds, files, a speed chart. [Details](docs/torrents.md).
- 🧩 **Extensions**: add-ons from a built-in store, a ZIP or a folder, which can add sources (videos from YouTube and other sites with the separate YouTube Downloader extension), react to events (webhooks, scripts) and bring settings, dialogs and a tab of their own; a page of their own above Settings. [Details](docs/extensions.md).
- ⬇️ **Downloads** with live progress (status, size, speed, ETA), pause and resume from the saved offset, retry, and several connections per file for speed.
- 🚦 **Queue and limits**: a cap on simultaneous downloads, a default speed per download, a speed of its own for a single download, and a total speed limit (KB/s, MB/s, Kbit/s or Mbit/s). Changes apply live.
- 🌙 **Download hours**: download only between two times of the day (a night data package, or a line that must stay free by day), in your time zone. A single download can start now regardless, or be set to begin at a chosen time.
- ✅ **Checksum verification**: tick *Verify the checksum* when adding, pick the type (MD5, SHA-1, SHA-256, SHA-512; recognised from the pasted text) and paste it. The finished file is checked in the background (the card says *Verifying* and shows how far it has got) and then gets a green tick. A file that does not match lands in the failed ones, where you can download it again, keep it anyway, or delete it together with the file; a file you keep is *Completed* with a warning icon beside it (its tooltip shows the two checksums).
- 🔗 **Adding**: paste a link (there is a paste button) and see the file's size and name before you start. If the link is a folder (a directory index page of Apache or nginx, or an FTP or SFTP folder), pick which files to download.
- 🗂️ **Categories** (Photo, Music, Video, Program, Archive, Other), detected from the name or the server, changeable, with optional folders per category.
- 💾 **Disk aware**: a ring shows the free space, a download that does not fit is refused or held until there is room.
- 🗄️ **Several disks**: mount more than one disk in the download folder and choose which one new downloads go to (asked on first run, changed in Settings, with the capacity of each), or pick a disk for a single download when you add it. [Details](docs/disks.md).
- 📊 **Statistics**: totals, success rate, data downloaded, average and peak speed, per category and for the last 14 days. They survive removing entries from the list.
- 🔎 **Lists**: sort, filter, search, select several downloads, archive finished ones. Show them as cards or as a compact table (the choice is remembered), where a click on a column header sorts by it.
- 📱 **Phone friendly**: installable web app, light / dark / black (for OLED) themes and eight accent colours, [English and Polish](#-languages).
- 🔒 **Safe by default**: password protected (set in the browser on first run), optional blocking of private addresses, file names are sanitised and nothing is written outside the download folder. An SSH server is only used after you have compared its fingerprint and trusted it.
- 🔔 **Update notice**: tells you when a new release is out and what changed, with the steps to update. It can be switched off.
- 🪶 **Light**: one Rust binary of about 24 MB (BitTorrent included), around 64 MB of RAM when idle (the BitTorrent engine only starts with the first torrent), no database server and no Node.js at runtime.

> [!NOTE]
> Status: usable, version 0.x. What comes next is in the [roadmap](docs/roadmap.md).

## 🚀 Quick start

```bash
git clone https://github.com/fwitkowski17/FetchBox.git fetchbox
cd fetchbox
mkdir -p data downloads && sudo chown 65532:65532 data downloads
docker compose up -d --build
docker compose logs fetchbox     # the line with the one-time "setup code"
```

Open <http://localhost:8080> and create your account with the setup code. Other ways to install (Proxmox LXC, DEB / RPM, Alpine, a plain binary) are in [docs/install.md](docs/install.md); check [docs/requirements.md](docs/requirements.md) first for the machine, the disk and the network FetchBox likes.

## 📚 Documentation

| | |
| --- | --- |
| [docs/requirements.md](docs/requirements.md) | what machine, disk and network FetchBox needs; slow disks and memory cards |
| [docs/install.md](docs/install.md) | Docker Compose, Proxmox LXC, DEB / RPM, Linux host script, Alpine, binary, source; updating |
| [docs/configuration.md](docs/configuration.md) | command-line options and environment, signing in, forgotten password |
| [docs/disks.md](docs/disks.md) | several disks mounted in the download folder |
| [docs/sources.md](docs/sources.md) | FTP, FTPS and SFTP sources, logins, trusted SSH servers |
| [docs/torrents.md](docs/torrents.md) | magnet links, `.torrent` files, statuses, limits, hours |
| [docs/extensions.md](docs/extensions.md) | the store, installing, what ships, safety |
| [docs/roadmap.md](docs/roadmap.md) | what may come next |
| [docs/SPEC.md](docs/SPEC.md) | the specification: architecture and every design decision |
| [docs/openapi.json](docs/openapi.json) | the HTTP API (OpenAPI 3.1), also served at `/api/openapi.json` |
| [plugins/README.md](plugins/README.md) | how to write an extension: the manifest, dependencies, resolvers, hooks, the interface, the store |
| [CONTRIBUTING.md](CONTRIBUTING.md) | how to develop, test, translate and release |
| [deploy/proxmox/README.md](deploy/proxmox/README.md) | the Proxmox LXC installer |

## 🌍 Languages

The interface is translated without a library, and a new language is one file and one line. The status of each:

| Language | Code | Status | Notes |
| --- | --- | --- | --- |
| Polski | `pl` | Complete, the reference | written first, by the maintainer; new texts are made in Polish |
| English | `en` | Complete | where the keys are declared in the code (`en.ts`); the other languages follow them |

"Complete" is enforced by the build: a language that lacks a key does not compile, and the tests check placeholders and plural forms. Your language is welcome: [how to add one](CONTRIBUTING.md#adding-a-language) takes an evening for the roughly 400 messages; start from the Polish file and keep its meaning. Messages that come from the backend (for example why a download could not be added) are shown as the server sent them and are not translated yet.


## 🤝 Contributing

Bug reports, ideas, translations and code are all welcome. Open an [issue](https://github.com/fwitkowski17/FetchBox/issues) first for anything bigger than a small fix. The short version of sending a change:

```bash
cargo run -p server -- --data-dir ./.dev/data --download-dir ./.dev/downloads   # backend
cd web && npm install && npm run dev                                           # web app on :5173, proxies /api to :8080
```

Before a pull request run `cargo fmt --all --check`, `cargo clippy --workspace --all-targets -- -D warnings`, `cargo test --workspace` and, in `web/`, `npm run check` and `npm test`; CI runs the same. Everything else (layout of the code, conventions, translations, releases) is in [CONTRIBUTING.md](CONTRIBUTING.md).

## 📄 License

MIT, as declared in `Cargo.toml`; see [LICENSE](LICENSE).
