# Configuration and signing in

## Configuration

Everything day to day (connections, limits, category folders, theme, language, update check) is in **Settings** in the web app and applies at once. The rest is on the command line and in the environment:

| Option | Meaning |
| --- | --- |
| `--data-dir <dir>` / `FETCHBOX_DATA_DIR` | where the database lives (default `./data`) |
| `--download-dir <dir>` / `FETCHBOX_DOWNLOAD_DIR` | where files are saved (default `./downloads`) |
| `--port <port>` / `FETCHBOX_PORT` | TCP port of the web interface (default `8080`; the Docker image listens on `80` inside, published as `8080`, and a new Proxmox container uses `80`). For the packages and the host script put it in `/etc/fetchbox/fetchbox.env`; a port below 1024 works there too |
| `--password-file <file>` | read the password from a file, e.g. a Docker secret |
| `--no-auth` | no password at all: see the caution below |
| `--block-private-urls` / `FETCHBOX_BLOCK_PRIVATE_URLS` | refuse links to loopback, private and link-local addresses (SSRF protection); off by default so you can fetch from a NAS |
| `--torrent-port <port>` / `FETCHBOX_TORRENT_PORT` | TCP and uTP port that BitTorrent peers connect to (default `6881`); nothing listens on it until the first torrent is added |
| `--torrent-peer-limit <count>` / `FETCHBOX_TORRENT_PEER_LIMIT` | simultaneous peer connections per torrent (default `64`, previously `128`). Use a positive number. Lower values can save memory and may reduce throughput on large swarms |
| `--plugins on\|off` / `FETCHBOX_PLUGINS` | switch extensions off for good (default `on`; they are also off while `--no-auth` is used, see [Extensions](extensions.md)) |
| `FETCHBOX_PLUGIN_INDEX_URL` | use another catalog for the extension store (a mirror, a fork) |
| `FETCHBOX_PASSWORD` | a fixed password (8+ characters) instead of one created in the browser |
| `FETCHBOX_INSTALL_METHOD` | how FetchBox was installed: `docker`, `package`, `lxc`, `script` or `source`. The installers set it, and the update notice shows only the steps of that method (without it, every way is listed) |
| `FETCHBOX_UPDATE_URL` | use another releases endpoint for the update check (a mirror, a fork) |
| `--log-activity` / `FETCHBOX_LOG_ACTIVITY` | log every added, paused, finished and removed download (with its average speed), settings changes, the download hours and sign-ins; without it the console shows start-up information, warnings and errors |
| `RUST_LOG` | log level of everything else, e.g. `debug` (default `info`) |

To diagnose BitTorrent memory use, set `RUST_LOG=info,torrent_memory=debug` and restart FetchBox.
It logs a sample every minute and on state changes observed by the one-second poll.
On Linux, compare `rss_kib` (resident memory of FetchBox) and `anon_kib` (its anonymous pages)
with `cgroup_anon_bytes` and `cgroup_file_bytes` (including file cache) for the process's cgroup v2.
The cgroup may include other processes and may cover only the service inside an LXC container.
Unavailable fields are omitted. After a download, allow 15 seconds without new downloads or file checks
for FetchBox to ask its allocator to return unused memory. After removing the last torrent, allow just over a minute for
the session to close. A completed torrent left running continues to seed.

> [!CAUTION]
> `--no-auth` lets **anyone who can reach the port** add and delete downloads and write files into your download folder. Use it only on a network you fully trust, never on one that is reachable from the internet.

> [!IMPORTANT]
> Put a reverse proxy with HTTPS in front when FetchBox is reachable beyond your LAN, and send `X-Forwarded-Proto: https` so the session cookie gets `Secure`.

The live updates use server-sent events: switch response buffering off for `/api/events` (the server already sends `X-Accel-Buffering: no`).

## Signing in

There is one shared password. In order of precedence:

1. **From the environment or a file** (`FETCHBOX_PASSWORD`, `--password-file`): it wins and cannot be changed in the app.
2. **In the browser on first run** (the default): the server starts locked and prints a one-time **setup code** to its log:

   ```text
   WARN fetchbox: first run: open the web UI and enter the setup code K7QM2XPD to create your account ...
   ```

   Open the app, walk through the short setup (language, look, password) and enter the code. The code guards a fresh server against whoever reaches it first and is new on every start until the account exists. The password is stored as an Argon2id hash and can be changed under *Settings > Password*, which signs out your other devices.
3. **No authentication**: `--no-auth`.

**Forgot the password?** There is no e-mail reset, because the server only keeps a hash. Reset it where the server runs; downloads and settings stay, and you create a new account with a new setup code:

```bash
# Docker Compose
docker compose stop fetchbox
docker compose run --rm fetchbox reset-password
docker compose up -d fetchbox
docker compose logs fetchbox      # the line with "setup code"

# Without Docker (same --data-dir as the server)
fetchbox --data-dir ./data reset-password
```

A password from `FETCHBOX_PASSWORD` or `--password-file` is not stored by the server: change it there and restart. For scripts: `POST /api/auth/login {"password": "..."}` sets a session cookie and returns a token usable as `Authorization: Bearer <token>`; after 5 failed attempts logins are locked for up to a minute.
