# ZMonitor Installation Guide

No source code, no build step, no manual Docker commands — the installer pulls a
prebuilt public image (`ghcr.io/vivekjaiswar/zmonitor`) and starts it for you.

## Server Requirements

* Ubuntu 22.04/24.04 LTS, Debian 11/12/13, or Windows Server 2019/2022 (see below)
* 2 vCPU minimum
* 4 GB RAM minimum
* 20 GB SSD minimum
* Public IP (a domain name is optional, see below)

## Install (Ubuntu / Debian)

Download and run the installer — it installs Docker if needed, pulls the ZMonitor
image, and starts it:

```bash
apt-get update && apt-get install -y curl   # skip if curl is already installed
curl -fsSL https://raw.githubusercontent.com/vivekjaiswar/zmonitor/main/install-zmonitor.sh -o install-zmonitor.sh
chmod +x install-zmonitor.sh
./install-zmonitor.sh
```

Some minimal/fresh server images (common on Debian LXC templates, some VPS
providers) don't ship `curl` at all, so the first line makes sure it's there
before trying to fetch the script.

When it finishes it prints the URL to open, e.g. `http://<server-ip>:3001`.

## Install (Windows Server)

ZMonitor's image is Linux-based, so Docker on Windows Server needs WSL2 and/or
Hyper-V enabled first (usually a one-time reboot). Because that step can
require a restart, `install-zmonitor.ps1` checks for a working Docker install
and gives you the setup link rather than trying to silently install it.

1. Install Docker if you haven't already — see
   [Docker Desktop for Windows](https://docs.docker.com/desktop/setup/install/windows-install/)
   (or [Docker Engine](https://docs.docker.com/engine/install/) directly for a
   headless server). Confirm it's running with `docker info`.
2. In an Administrator PowerShell prompt:

```powershell
Invoke-WebRequest -Uri "https://raw.githubusercontent.com/vivekjaiswar/zmonitor/main/install-zmonitor.ps1" -OutFile install-zmonitor.ps1
.\install-zmonitor.ps1
```

Optional parameters, e.g. `.\install-zmonitor.ps1 -Port 8080 -InstallDir "D:\zmonitor"`.

It also registers a daily `ZMonitor Update` scheduled task (around 03:00) that works like the
Linux auto-update below. Turn it off with `Disable-ScheduledTask -TaskName 'ZMonitor Update'`.
The task runs as SYSTEM, so it needs a Docker engine that runs without a logged-in user
(Docker Engine, not Docker Desktop).

> **Note:** this path is newer and hasn't been battle-tested across the range
> of Windows Server configurations the way the Linux installer has. Please
> verify it end-to-end before relying on it for a real customer install.

### With a domain + automatic HTTPS

If you have a domain already pointed at the server's IP (an `A` record), pass it
in and the installer also configures Nginx as a reverse proxy and issues a free
Let's Encrypt certificate:

```bash
DOMAIN=monitor.example.com ./install-zmonitor.sh
```

### Other options

Environment variables you can set before running the script:

| Variable            | Default         | Purpose                                  |
|---------------------|------------------|-------------------------------------------|
| `ZMONITOR_VERSION`  | `latest`         | Image tag to pull (e.g. a pinned release) |
| `ZMONITOR_PORT`      | `3001`           | Host port to expose                       |
| `ZMONITOR_DIR`       | `/opt/zmonitor`  | Where the compose file + data are stored  |
| `DOMAIN`             | unset            | Enables Nginx + Let's Encrypt SSL          |
| `ZMONITOR_BIND`      | `127.0.0.1` with `DOMAIN`, else `0.0.0.0` | Host address the port listens on |

The script is safe to re-run — running it again pulls the latest image and
recreates the container in place, so it also doubles as the upgrade command.
When upgrading an older install, re-download `install-zmonitor.sh` first so you
get the auto-updater setup, and take a stopped backup (below) beforehand.

## Automatic updates

The installer adds a daily systemd timer (around 03:00 server time) that pulls the
newest ZMonitor image. Before switching, it stops ZMonitor and copies the data
directory to `data.pre-update`. If the new version is not healthy within 10 minutes,
it restores that copy and the previous image, and skips that image from then on.

```bash
sudo systemctl list-timers zmonitor-update.timer   # next run
sudo journalctl -u zmonitor-update                  # what each run did
sudo zmonitor-update                                # update now
sudo systemctl disable --now zmonitor-update.timer  # turn automatic updates off
```

An update needs free disk space for one extra copy of the data directory.

## Verify

```bash
docker ps                 # container should show "healthy"
docker logs zmonitor      # tail startup logs
```

## Backup

All monitor data lives in the data directory (default `/opt/zmonitor/data`,
including `mariadb/` when using embedded MariaDB). Stop ZMonitor first so the
database flushes cleanly, and preserve ownership with `-p`:

```bash
cd /opt/zmonitor && docker compose stop
tar -czpf zmonitor-data-backup-$(date +%F).tar.gz -C /opt/zmonitor data
cd /opt/zmonitor && docker compose up -d
```

## Restore

```bash
cd /opt/zmonitor && docker compose stop
tar -xzpf zmonitor-data-backup-<date>.tar.gz -C /opt/zmonitor
cd /opt/zmonitor && docker compose up -d
```
