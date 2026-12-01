# Sources and logins

Besides `http://` and `https://`, FetchBox downloads from FTP and SFTP servers: paste the address in the add dialog like any other link. A folder shows a list to choose files from. Pause, resume from the saved offset, limits, hours, the queue and the checksum check work as for HTTP.

| Address | Protocol | Notes |
| --- | --- | --- |
| `ftp://host/path/file` | FTP, plain | Port 21. Anonymous unless you give a login. The password is not encrypted on the way. |
| `ftps://host/path/file` | FTP over TLS | Port 21 with `AUTH TLS`, or TLS from the first byte on port 990. The certificate must be one that browsers trust. |
| `sftp://host/path/file` | SSH file transfer | Port 22. Needs a user name and a password. |

- **Paths.** FTP paths start in the folder the login lands in, so `ftp://host/pub/a.iso` is `pub/a.iso` there; write `ftp://host//srv/a.iso` for the root. SFTP paths are absolute (`sftp://host/srv/a.iso`); write `sftp://host/~/a.iso` for a path in the home folder.
- **Logins.** Tick *This address needs a login* (for SFTP it is always on), or write `ftp://user:password@host/file` and FetchBox takes the login out of the address. The password is kept on the server, in its database, so a paused or restarted download can go on; it is never shown again, returned by the API or written to the log. Plain `http://` and `ftp://` send it unencrypted, and the dialog says so. The same login also works for HTTP servers that ask for basic authentication.
- **SSH servers must be trusted first.** SFTP has no certificate authorities: a server is believed because its key is the one you accepted. The first time you use a server, the dialog shows its fingerprint (`SHA256:...`, the same as `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub` prints on the server); compare it and press *Trust this server*. No password is sent before that. If the key of a trusted server changes, nothing is sent and the dialog says so, which is what a reinstalled server looks like but also what a man in the middle looks like. The accepted keys are listed under **Settings → Trusted SSH servers**, where you can forget them.
- **One connection.** FTP and SFTP use a single connection per download, whatever *Connections per download* says: servers often allow only a few per user, and these protocols do not need more to fill a line.

> [!NOTE]
> Not supported yet: SFTP with a private key (only a password), FTPS servers with a self-signed certificate, active-mode FTP, and changing the login of a download after it was added (remove it and add it again). FTP and SFTP are tested against vsftpd and OpenSSH and against test servers, but not against every server out there: if one misbehaves, please open an [issue](https://github.com/fwitkowski17/FetchBox/issues) with its name.
