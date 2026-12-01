#!/usr/bin/env bash
# Installs FetchBox on a Linux host as a service (systemd, or OpenRC on Alpine): downloads the release
# binary, creates a service user and the folders, writes the unit or init script and starts it. Nothing
# is compiled. On Alpine (musl) the musl build is chosen by itself; needs `apk add bash curl` first.
#
#   curl -fsSL https://raw.githubusercontent.com/fwitkowski17/FetchBox/main/deploy/install.sh | sudo bash
#   curl -fsSL .../install.sh | sudo bash -s -- install --port 9000 --download-dir /mnt/nas/downloads
#   sudo ./install.sh update
#   sudo ./install.sh uninstall [--purge]
#
# Run `./install.sh help` for all options. Needs root, bash, systemd or OpenRC, curl (or wget), tar and
# sha256sum.
#
# Layout:
#   /usr/local/bin/fetchbox               the program (the web app is inside it)
#   /etc/fetchbox/fetchbox.env            settings read by the service (kept by update and uninstall)
#   /etc/systemd/system/fetchbox.service  the unit (written by `install`; OpenRC: /etc/init.d/fetchbox,
#                                         log in /var/log/fetchbox.log)
#   /var/lib/fetchbox                     the database
#   /var/lib/fetchbox/downloads           downloads, unless --download-dir says otherwise

# The whole script is one function that runs at the very end, so a half-downloaded copy piped into
# bash does nothing.
main() {
  set -euo pipefail

  local REPO="fwitkowski17/FetchBox"
  local RELEASES="${FETCHBOX_RELEASES_URL:-https://github.com/${REPO}/releases}"
  local BIN="/usr/local/bin/fetchbox"
  local CONF_DIR="/etc/fetchbox"
  local ENV_FILE="${CONF_DIR}/fetchbox.env"
  local UNIT="/etc/systemd/system/fetchbox.service"
  local INITD="/etc/init.d/fetchbox"
  local LOGFILE="/var/log/fetchbox.log"
  local DATA_DIR="/var/lib/fetchbox"

  local action="install" version="latest" port="8080" download_dir="" svc_user="fetchbox"
  local start=1 purge=0
  tmp="" # global: the EXIT trap runs after main has returned

  say() { printf '%s\n' "$*"; }
  warn() { printf 'warning: %s\n' "$*" >&2; }
  die() { printf 'error: %s\n' "$*" >&2; exit 1; }

  usage() {
    cat <<'EOT'
FetchBox installer for a Linux host with systemd, or with OpenRC (Alpine).

Usage: install.sh [install|update|uninstall|help] [options]

install (default)
  --version X.Y.Z      release to install (default: the latest)
  --port N             port of the web interface (default: 8080); it can be changed later with
                       FETCHBOX_PORT in /etc/fetchbox/fetchbox.env
  --download-dir DIR   where downloads go (default: /var/lib/fetchbox/downloads)
  --user NAME          run as this existing user instead of a new "fetchbox" user, e.g. the
                       owner of a NAS folder
  --no-start           write everything but do not enable or start the service

update
  --version X.Y.Z      release to install (default: the latest)
  Replaces the program and restarts the service. The database, the settings and the unit stay.

uninstall
  --purge              also remove the database, the settings and the service user
  Downloaded files are never removed.
EOT
  }

  # ---- arguments -------------------------------------------------------------------------------
  if [[ $# -gt 0 ]]; then
    case "$1" in
      install | update | uninstall)
        action="$1"
        shift
        ;;
      help | -h | --help)
        usage
        return 0
        ;;
    esac
  fi
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --version)
        [[ $# -ge 2 ]] || die "--version needs a value"
        version="${2#v}"
        shift 2
        ;;
      --port)
        [[ $# -ge 2 ]] || die "--port needs a value"
        port="$2"
        shift 2
        ;;
      --download-dir)
        [[ $# -ge 2 ]] || die "--download-dir needs a value"
        download_dir="$2"
        shift 2
        ;;
      --user)
        [[ $# -ge 2 ]] || die "--user needs a value"
        svc_user="$2"
        shift 2
        ;;
      --no-start)
        start=0
        shift
        ;;
      --purge)
        purge=1
        shift
        ;;
      help | -h | --help)
        usage
        return 0
        ;;
      *) die "unknown option: $1 (see: install.sh help)" ;;
    esac
  done

  if ! [[ "$port" =~ ^[0-9]+$ ]] || ((port < 1 || port > 65535)); then
    die "--port must be a number from 1 to 65535"
  fi
  [[ "$svc_user" =~ ^[a-z_][a-z0-9_-]*$ ]] || die "--user: not a valid user name"
  if [[ -n "$download_dir" ]]; then
    [[ "$download_dir" == /* ]] || die "--download-dir must be an absolute path"
    [[ "$download_dir" =~ ^[A-Za-z0-9_./@+-]+$ ]] || die "--download-dir: use only letters, digits and _ . / @ + - in the path"
  fi
  [[ "$version" == latest || "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$ ]] || die "--version must look like 0.7.0"

  [[ "$(id -u)" -eq 0 ]] || die "run as root (sudo)"
  [[ "$(uname -s)" == Linux ]] || die "Linux only"
  # The init system: systemd, or OpenRC (Alpine).
  local init=""
  if command -v systemctl >/dev/null; then
    init="systemd"
  elif command -v rc-service >/dev/null; then
    init="openrc"
  else
    die "systemd or OpenRC is required (neither systemctl nor rc-service found)"
  fi

  # A DEB or RPM of FetchBox owns /usr/bin/fetchbox and its own unit: two installs would fight.
  if { command -v dpkg-query >/dev/null && dpkg-query -W fetchbox >/dev/null 2>&1; } ||
    { command -v rpm >/dev/null && rpm -q fetchbox >/dev/null 2>&1; }; then
    die "FetchBox is installed from a package: manage it with apt or dnf (see the README), not with this script"
  fi

  # ---- helpers ---------------------------------------------------------------------------------
  fetch() { # fetch URL FILE
    if command -v curl >/dev/null; then
      curl -fsSL --retry 3 --connect-timeout 15 -o "$2" "$1"
    elif command -v wget >/dev/null; then
      wget -q -O "$2" "$1"
    else
      die "curl or wget is required"
    fi
  }

  is_musl() { # musl systems (Alpine) need the musl build; FETCHBOX_LIBC=musl|glibc overrides the guess
    case "${FETCHBOX_LIBC:-}" in
      musl) return 0 ;;
      glibc) return 1 ;;
    esac
    [[ -e /etc/alpine-release ]] || { command -v ldd >/dev/null && ldd --version 2>&1 | grep -qi musl; }
  }

  asset_name() {
    local cpu libc=""
    case "$(uname -m)" in
      x86_64 | amd64) cpu="x86_64" ;;
      aarch64 | arm64) cpu="aarch64" ;;
      *) die "no release for the CPU $(uname -m) (x86_64 and aarch64 only)" ;;
    esac
    if is_musl; then libc="musl-"; fi
    echo "fetchbox-linux-${libc}${cpu}.tar.gz"
  }

  # Downloads the release, checks its checksum and unpacks the program into $tmp/fetchbox.
  download_binary() {
    local asset base
    asset="$(asset_name)"
    if [[ "$version" == latest ]]; then
      base="${RELEASES}/latest/download"
    else
      base="${RELEASES}/download/v${version}"
    fi
    say "Downloading ${asset} (${version})..."
    fetch "${base}/${asset}" "${tmp}/${asset}" || die "cannot download ${base}/${asset} (is there such a release?)"
    fetch "${base}/${asset}.sha256" "${tmp}/${asset}.sha256" || die "cannot download the checksum ${asset}.sha256"
    (cd "$tmp" && sha256sum -c -s "${asset}.sha256") || die "the checksum of ${asset} does not match"
    tar -xzf "${tmp}/${asset}" -C "$tmp" fetchbox || die "cannot unpack ${asset}"
    chmod 0755 "${tmp}/fetchbox"
    # Also proves that this system can run it (libc, CPU) before anything is replaced.
    "${tmp}/fetchbox" --version >/dev/null 2>&1 || die "the downloaded program does not run on this system"
  }

  new_version() { "${tmp}/fetchbox" --version; }

  place_binary() {
    install -m 0755 "${tmp}/fetchbox" "${BIN}.new"
    mv -f "${BIN}.new" "$BIN"
  }

  unit_user() { # the user the installed unit or init script runs as
    if [[ "$init" == openrc ]]; then
      { sed -n 's/^command_user="\([^:"]*\).*/\1/p' "$INITD" 2>/dev/null || true; } | head -n1
    else
      { sed -n 's/^User=//p' "$UNIT" 2>/dev/null || true; } | head -n1
    fi
  }

  write_env_file() {
    install -d -m 0755 "$CONF_DIR"
    [[ -e "$ENV_FILE" ]] && return 0 # settings of an earlier install are kept
    cat >"$ENV_FILE" <<'EOT'
# Settings of the FetchBox service (read by systemd, or sourced by the OpenRC init script). Restart after
# a change: systemctl restart fetchbox (OpenRC: rc-service fetchbox restart)
#
# A fixed password (at least 8 characters). Leave it unset to create the account in the browser
# on first run, with the setup code from `journalctl -u fetchbox` (OpenRC: /var/log/fetchbox.log). A password set here wins and
# cannot be changed in the web interface.
#FETCHBOX_PASSWORD=
#
# Port of the web interface (the one given at install time, 8080 unless --port said otherwise). Any
# port works, also one below 1024: the service is allowed to listen on one.
#FETCHBOX_PORT=8080
#
# Port that BitTorrent peers connect to (TCP and uTP; default 6881).
#FETCHBOX_TORRENT_PORT=6881
#
# Log every download, settings change and sign-in to the journal (OpenRC: the log file).
#FETCHBOX_LOG_ACTIVITY=true
#
# Log level of everything else, e.g. debug.
#RUST_LOG=info
EOT
    chown "root:${svc_user}" "$ENV_FILE"
    chmod 0640 "$ENV_FILE"
  }

  write_unit() {
    cat >"$UNIT" <<EOT
[Unit]
Description=FetchBox download manager
Documentation=https://github.com/${REPO}
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
User=${svc_user}
Group=${svc_group}
WorkingDirectory=${DATA_DIR}
# Tells the app how it was installed, so its update notice shows the steps of this script.
Environment=FETCHBOX_INSTALL_METHOD=script
# The port is a variable, not a flag, so that ${ENV_FILE} (read next) can change it.
Environment=FETCHBOX_PORT=${port}
EnvironmentFile=-${ENV_FILE}
ExecStart=${BIN} --data-dir ${DATA_DIR} --download-dir ${download_dir}
Restart=on-failure
RestartSec=3

# The service may write to its database and to the downloads, nothing else. The one privilege it has
# is listening on a port below 1024 (--port 80, or FETCHBOX_PORT=80 in ${ENV_FILE}) without being root.
AmbientCapabilities=CAP_NET_BIND_SERVICE
CapabilityBoundingSet=CAP_NET_BIND_SERVICE
NoNewPrivileges=true
PrivateTmp=true
PrivateDevices=true
ProtectSystem=strict
ProtectHome=read-only
ProtectKernelTunables=true
ProtectKernelModules=true
ProtectControlGroups=true
RestrictSUIDSGID=true
LockPersonality=true
ReadWritePaths=${DATA_DIR} ${download_dir}

[Install]
WantedBy=multi-user.target
EOT
  }

  write_openrc_script() {
    cat >"$INITD" <<EOT
#!/sbin/openrc-run
description="FetchBox download manager"

supervisor=supervise-daemon
command="${BIN}"
command_args="--data-dir ${DATA_DIR} --download-dir ${download_dir}"
command_user="${svc_user}:${svc_group}"
output_log="${LOGFILE}"
error_log="${LOGFILE}"
respawn_delay=3
# Lets the service listen on a port below 1024 (--port 80) without being root (OpenRC 0.45 and newer).
capabilities="^cap_net_bind_service"

depend() {
  need net
  after firewall
}

start_pre() {
  # Same variables as the systemd unit; the settings file is read last, so it can override the port.
  set -a
  FETCHBOX_INSTALL_METHOD=script
  FETCHBOX_PORT=${port}
  [ -r ${ENV_FILE} ] && . ${ENV_FILE}
  set +a
  checkpath --file --owner ${svc_user}:${svc_group} --mode 0640 ${LOGFILE}
}
EOT
    chmod 0755 "$INITD"
  }

  write_service() { # the unit, or the OpenRC init script
    if [[ "$init" == openrc ]]; then write_openrc_script; else write_unit; fi
  }

  service_reload() { [[ "$init" == openrc ]] || systemctl daemon-reload; }
  service_enable_start() {
    if [[ "$init" == openrc ]]; then
      rc-update add fetchbox default >/dev/null
      rc-service fetchbox start
    else
      systemctl enable --now fetchbox
    fi
  }
  service_is_active() {
    if [[ "$init" == openrc ]]; then rc-service fetchbox status >/dev/null 2>&1; else systemctl is-active --quiet fetchbox; fi
  }
  service_stop() { if [[ "$init" == openrc ]]; then rc-service fetchbox stop; else systemctl stop fetchbox; fi; }
  service_start() { if [[ "$init" == openrc ]]; then rc-service fetchbox start; else systemctl start fetchbox; fi; }

  can_write() { # can_write USER DIR
    if command -v runuser >/dev/null; then
      runuser -u "$1" -- test -w "$2" 2>/dev/null
    else
      su -s /bin/sh "$1" -c "test -w '$2'" 2>/dev/null
    fi
  }

  host_ip() { { hostname -I 2>/dev/null || hostname -i 2>/dev/null || true; } | awk '{print $1}'; }

  setup_code() { # the one-time code the first start writes to the journal (OpenRC: to the log file)
    local code="" _
    for _ in $(seq 1 20); do
      if [[ "$init" == openrc ]]; then
        code="$(grep -o 'setup code [A-Z0-9]\{8\}' "$LOGFILE" 2>/dev/null | tail -n1 | awk '{print $3}' || true)"
      else
        code="$(journalctl -u fetchbox --no-pager 2>/dev/null | grep -o 'setup code [A-Z0-9]\{8\}' | tail -n1 | awk '{print $3}' || true)"
      fi
      [[ -n "$code" ]] && break
      sleep 1
    done
    printf '%s' "$code"
  }

  # ---- actions ---------------------------------------------------------------------------------
  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' EXIT

  case "$action" in
    install)
      if ((start)) && [[ "$init" == systemd && ! -d /run/systemd/system ]]; then
        die "systemd is not running on this host; use --no-start to only write the files"
      fi
      [[ ! -e "$UNIT" && ! -e "$INITD" && ! -e "$BIN" ]] || die "FetchBox is already installed. To upgrade run: install.sh update"
      [[ -n "$download_dir" ]] || download_dir="${DATA_DIR}/downloads"
      local made_user=0 svc_group
      if id -u "$svc_user" >/dev/null 2>&1; then
        svc_group="$(id -gn "$svc_user")"
        [[ "$svc_user" == fetchbox ]] || say "Running as the existing user ${svc_user}."
      else
        [[ "$svc_user" == fetchbox ]] || die "the user ${svc_user} does not exist"
        if command -v useradd >/dev/null; then
          useradd --system --user-group --home-dir "$DATA_DIR" --no-create-home --shell /usr/sbin/nologin fetchbox
        elif command -v adduser >/dev/null && command -v addgroup >/dev/null; then
          addgroup -S fetchbox # busybox (Alpine)
          adduser -S -D -H -h "$DATA_DIR" -s /sbin/nologin -G fetchbox fetchbox
        else
          die "neither useradd nor adduser found"
        fi
        svc_group="fetchbox"
        made_user=1
      fi

      download_binary
      new="$(new_version)"

      install -d -m 0750 -o "$svc_user" -g "$svc_group" "$DATA_DIR"
      if [[ ! -d "$download_dir" ]]; then
        install -d -m 0755 -o "$svc_user" -g "$svc_group" "$download_dir"
      fi
      if ! can_write "$svc_user" "$download_dir"; then
        warn "${svc_user} cannot write to ${download_dir}: give it access (chown, or an ACL with setfacl) before downloading"
      fi
      place_binary
      write_env_file
      write_service
      service_reload
      say "Installed ${new}."
      ((made_user)) && say "Created the service user ${svc_user}."

      if ((start)); then
        service_enable_start
        local code ip
        code="$(setup_code)"
        ip="$(host_ip)"
        say ""
        say "FetchBox is running: http://${ip:-<this host>}:${port}"
        if [[ -n "$code" ]]; then
          say "Setup code (enter it in the web interface to create the account): ${code}"
        else
          if [[ "$init" == openrc ]]; then
            say "Setup code: grep 'setup code' ${LOGFILE}"
          else
            say "Setup code: journalctl -u fetchbox | grep 'setup code'"
          fi
        fi
        if [[ "$init" == openrc ]]; then
          say "Settings: ${ENV_FILE}   Logs: tail -f ${LOGFILE}"
        else
          say "Settings: ${ENV_FILE}   Logs: journalctl -u fetchbox -f"
        fi
      elif [[ "$init" == openrc ]]; then
        say "Not started. To start it: rc-update add fetchbox default && rc-service fetchbox start"
      else
        say "Not started. To start it: systemctl enable --now fetchbox"
      fi
      ;;

    update)
      [[ -x "$BIN" && ( -e "$UNIT" || -e "$INITD" ) ]] || die "FetchBox is not installed here. To install it run: install.sh"
      download_binary
      new="$(new_version)"
      old="$("$BIN" --version 2>/dev/null || true)"
      if [[ "$new" == "$old" ]]; then
        say "Already up to date (${old})."
        return 0
      fi
      local was_active=0
      service_is_active && was_active=1
      ((was_active)) && service_stop
      place_binary
      # A unit written by an earlier version of this script does not tell the app how it was
      # installed; add that one line (nothing else of the unit is touched).
      if [[ "$init" == systemd ]] && ! grep -q '^Environment=FETCHBOX_INSTALL_METHOD=' "$UNIT"; then
        sed -i '/^EnvironmentFile=/i Environment=FETCHBOX_INSTALL_METHOD=script' "$UNIT"
        systemctl daemon-reload
      fi
      ((was_active)) && service_start
      say "Updated ${old:-unknown} -> ${new}. The database and the settings were not touched."
      ;;

    uninstall)
      [[ -e "$UNIT" || -e "$INITD" || -e "$BIN" || -e "$CONF_DIR" || -d "$DATA_DIR" ]] || die "FetchBox is not installed here"
      svc_user="$(unit_user)"
      svc_user="${svc_user:-fetchbox}"
      if [[ "$init" == openrc ]]; then
        rc-service fetchbox stop 2>/dev/null || true
        rc-update del fetchbox default 2>/dev/null || true
        rm -f "$INITD"
      elif [[ -e "$UNIT" ]]; then
        systemctl disable --now fetchbox 2>/dev/null || true
      fi
      rm -f "$UNIT" "$BIN"
      service_reload
      if ((purge)); then
        rm -rf "$DATA_DIR/fetchbox.db" "$DATA_DIR/fetchbox.db-wal" "$DATA_DIR/fetchbox.db-shm" \
          "$DATA_DIR/plugins" "$DATA_DIR/plugin-data" "$CONF_DIR"
        rm -f "$LOGFILE"
        rmdir "$DATA_DIR" 2>/dev/null || true
        # Only the user this script created.
        if [[ "$svc_user" == fetchbox ]] && id -u fetchbox >/dev/null 2>&1; then
          { userdel fetchbox 2>/dev/null || deluser fetchbox 2>/dev/null || true; }
        fi
        say "Removed the service, the program, the database, the extensions and the settings. Downloaded files were left alone."
      else
        say "Removed the service and the program. Kept: ${DATA_DIR} (database, extensions), ${CONF_DIR} (settings) and all downloads."
        say "Remove those too with: install.sh uninstall --purge"
      fi
      ;;
  esac
}

main "$@"
