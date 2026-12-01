# Roadmap

Ideas in rough order, with no promised dates. The ones marked 🧭 are being designed.

- 🧲 **More for torrents**: choosing the files of a torrent, a queue, stopping at a ratio, torrents in the statistics, a count of seeds, IPv6 and UPnP (what is there now is [the page](torrents.md)).
- 🌍 **More kinds of sources**, behind the same queue, limits, hours, statistics and checksum check (FTP, FTPS and SFTP are done, see [Sources and logins](sources.md)):
  - **WebDAV** (for example a Nextcloud or a NAS), over HTTPS with the same segmented download where the server allows ranges.
  - **S3-compatible storage** (Amazon S3, Cloudflare R2, MinIO, Backblaze B2 and the like): a pre-signed link should already work as an ordinary HTTPS address; a direct `s3://bucket/key` address with your own keys is the part to be added. Providers differ in the details, so each one will be checked before it is listed as supported.
  - The rest of FTP and SFTP: SFTP with a private key, FTPS with a self-signed certificate (trusted by its fingerprint, like an SSH key).
- 🔑 **More ways to authorize a download**: a user name and password already work for HTTP (basic authentication), FTP, FTPS and SFTP. Still to come: tokens and your own headers (a private server, a Nextcloud share, a link behind a login, a private S3 bucket), and changing the login of a download that already exists.
- 📈 **Metrics for Prometheus and VictoriaMetrics**: a `/metrics` endpoint in the Prometheus text format (downloads by state, queue length, current and total speed, bytes fetched, disk space), which both scrape as they are, plus an example Grafana dashboard. Pushing to VictoriaMetrics may follow.
- 🧩 **More for extensions**: more extensions for the store (a VictoriaMetrics exporter, an MCP bridge, pages with links to scan), calls from an extension into FetchBox (adding and listing downloads), a stricter sandbox for their programs, and an interface that an extension draws itself (what is there now: [Extensions](extensions.md)).
- 📬 **A package repository**: `apt` and `dnf` pick up new releases by themselves, instead of installing a downloaded file.
- 🏔️ **An Alpine package** (`.apk`) and an Alpine Proxmox installer; Alpine itself is supported already ([Alpine install](install.md#alpine-musl-openrc)).
- 🌐 **More languages**: [one file and one line each](../CONTRIBUTING.md#adding-a-language).

> [!TIP]
> Wishes and bug reports go into the [issues](https://github.com/fwitkowski17/FetchBox/issues).
