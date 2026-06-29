# Learnix Labs — Linux & DevOps Internship (Weeks 3 & 4)

**Intern:** Sabarish R  
**Track:** Track 2 — Linux & DevOps  
**Phase:** Final Phase — Infrastructure, Hardening & Resilience

---

## Table of Contents

1. [Architecture Overview](#architecture-overview)
2. [Directory Structure](#directory-structure)
3. [How to Execute — Step by Step](#how-to-execute)
4. [Script Breakdown](#script-breakdown)
5. [Resilience Testing](#resilience-testing)
6. [Logging Architecture](#logging-architecture)
7. [Video Walkthrough Guide](#video-walkthrough-guide)
8. [Security Hardening Checklist](#security-hardening-checklist)

---

## Architecture Overview

```
┌─────────────────────────────────────────────────────────────────┐
│                    Ubuntu Server (VM/Bare Metal)                 │
│                                                                  │
│  ┌──────────┐    ┌──────────────┐    ┌──────────────────────┐  │
│  │  UFW     │    │    Nginx     │    │   Fail2Ban           │  │
│  │ Firewall │───▶│  Web Server  │    │  (Brute-Force Prot.) │  │
│  │ 22/80/443│    │  (monitored) │    └──────────────────────┘  │
│  └──────────┘    └──────┬───────┘                               │
│                         │ logs                                   │
│  ┌──────────────────────▼───────────────────────────────────┐  │
│  │              /var/log/learnix/  (Central Logging)         │  │
│  │   central.log │ security.log │ alerts.log │ master.log    │  │
│  │   events.log (JSON) │ events.db (SQLite)                  │  │
│  └──────────────────────▲───────────────────────────────────┘  │
│                         │ writes                                 │
│  ┌──────────────────────┴───────────────────────────────────┐  │
│  │                    monitor.sh (Watchdog)                   │  │
│  │   Runs every 1 min via cron                               │  │
│  │   Detects: is nginx running?                              │  │
│  │   If DOWN → auto-restart (up to 3 attempts)              │  │
│  │   Logs every event to events.log + SQLite DB              │  │
│  └──────────────────────────────────────────────────────────┘  │
│                                                                  │
│  ┌───────────────┐   ┌──────────────┐   ┌──────────────────┐  │
│  │   setup.sh    │   │  harden.sh   │   │ health-check.sh  │  │
│  │  (bootstrap)  │   │  (security)  │   │  (daily report)  │  │
│  └───────────────┘   └──────────────┘   └──────────────────┘  │
└─────────────────────────────────────────────────────────────────┘
```

---

## Directory Structure

```
learnix-devops/
├── README.md                          ← This file
├── progress-log.md                    ← Day-by-day activity log
│
├── scripts/
│   ├── setup.sh                       ← Step 1: Bootstrap infrastructure
│   ├── harden.sh                      ← Step 2: Security hardening
│   ├── monitor.sh                     ← Step 3: Watchdog (resilience proof)
│   └── health-check.sh                ← Daily health report (run by cron)
│
├── configs/
│   └── rsyslog-learnix.conf           ← Central logging rules
│
└── logs/
    └── .gitkeep                       ← Placeholder (actual logs in /var/log/learnix)
```

> **Runtime log location:** `/var/log/learnix/`  
> (Separate from the repo — not committed to Git)

---

## How to Execute

### Prerequisites

- Ubuntu 20.04+ or Debian 11+ (VM, WSL2, or bare metal)
- Root / sudo access
- Internet connection (for `apt-get`)

---

### Step 1 — Clone the Repository

```bash
git clone https://github.com/<YOUR_USERNAME>/learnix-devops.git
cd learnix-devops
```

---

### Step 2 — Make Scripts Executable

```bash
chmod +x scripts/setup.sh
chmod +x scripts/harden.sh
chmod +x scripts/monitor.sh
chmod +x scripts/health-check.sh
```

---

### Step 3 — Run Setup (Infrastructure)

```bash
sudo ./scripts/setup.sh
```

**What this does:**
- Updates system packages
- Installs: nginx, rsyslog, fail2ban, ufw, logrotate, cron
- Creates system user `learnix`
- Deploys nginx status page
- Configures rsyslog for central logging
- Sets up logrotate (daily, 7-day retention)
- Configures cron: monitor every 1 min, health check at 6 AM
- Takes initial config snapshot to `/var/backups/learnix/`
- Initializes SQLite event database

**Expected output:**
```
╔═══════════════════════════════════════════╗
║   Learnix Labs — Infrastructure Setup     ║
╚═══════════════════════════════════════════╝

[INFO] Root privileges confirmed.
[INFO] System packages updated successfully.
[INFO] nginx installed successfully.
...
✔ Infrastructure Setup Successful

Services Running:
  ✔ nginx
  ✔ rsyslog
  ✔ fail2ban
  ✔ cron
```

---

### Step 4 — Run Hardening

```bash
sudo ./scripts/harden.sh
```

**What this does:**
- SSH: Disables root login, sets max 3 auth tries, disables X11 forwarding
- UFW Firewall: Deny all → allow only 22 (SSH), 80 (HTTP), 443 (HTTPS)
- Fail2Ban: 3-strike 1-hour ban for SSH and Nginx
- Kernel (sysctl): SYN flood protection, ASLR, no IP forwarding, martian logging
- File permissions: Locks down `/etc/shadow`, `/etc/ssh/sshd_config`
- Nginx: Adds X-Frame-Options, X-XSS-Protection, CSP, HSTS headers, hides version
- Audit logging: Monitors `/etc/passwd`, `/etc/shadow`, `sshd_config` writes

**Expected output:**
```
✔ System Hardening Applied Successfully

Hardening Checklist:
  ✔ SSH: Root login disabled, max 3 auth tries
  ✔ UFW Firewall: Only ports 22, 80, 443 open
  ✔ Fail2Ban: 3-strike ban on SSH + Nginx
  ✔ Kernel: SYN flood protection, ASLR, no IP forwarding
  ✔ File Permissions: /etc/shadow, sshd_config locked down
  ✔ Nginx: Security headers, version token hidden
  ✔ Audit Logging: Sensitive file access monitored
```

---

### Step 5 — Run Monitor (Resilience Test)

**Option A — Single check (what cron runs every minute):**
```bash
sudo ./scripts/monitor.sh
```

**Option B — Live watch mode (for video demo):**
```bash
sudo ./scripts/monitor.sh --watch
```

**Option C — Dashboard:**
```bash
sudo ./scripts/monitor.sh --dashboard
```

---

### Step 6 — Verify Logs

```bash
# Tail all logs live
tail -f /var/log/learnix/monitor.log

# View structured JSON event log
tail -f /var/log/learnix/events.log

# Pretty-print events
cat /var/log/learnix/events.log | python3 -c "
import sys, json
for line in sys.stdin:
    try:
        d = json.loads(line.strip())
        print(f\"[{d['timestamp']}] {d['event']:25} → {d['message']}\")
    except: pass
"

# Check what cron logged
cat /var/log/learnix/cron.log

# View SQLite DB
sqlite3 /var/log/learnix/events.db "SELECT * FROM events ORDER BY id DESC LIMIT 20;"
```

---

## Script Breakdown

### `setup.sh`

| Function | Purpose |
|----------|---------|
| `preflight_check()` | Verifies root access and internet |
| `init_logging()` | Creates `/var/log/learnix/` with correct permissions |
| `update_system()` | `apt-get update && upgrade` |
| `install_packages()` | Installs all required packages |
| `create_users()` | Creates `learnix` system user with home dirs |
| `configure_nginx()` | Enables nginx + deploys status page |
| `configure_rsyslog()` | Deploys central logging config |
| `configure_logrotate()` | Sets daily rotation, 7-day retention |
| `configure_cron()` | Deploys cron jobs for monitor + health check |
| `setup_data_persistence()` | Config snapshots + SQLite DB init |

### `harden.sh`

| Function | Purpose |
|----------|---------|
| `harden_ssh()` | Edits `sshd_config`, reloads SSH |
| `configure_firewall()` | UFW rules, enable firewall |
| `configure_fail2ban()` | Writes `jail.local`, restarts fail2ban |
| `harden_kernel()` | Writes `/etc/sysctl.d/99-learnix-harden.conf` |
| `harden_file_permissions()` | `chmod` on sensitive files |
| `disable_unused_services()` | Disables bluetooth, cups, avahi, rpcbind |
| `setup_audit_logging()` | Installs auditd, writes rules |
| `harden_nginx()` | Security headers in nginx conf.d |

### `monitor.sh`

| Mode | Command | Purpose |
|------|---------|---------|
| Single check | `./monitor.sh` | Run once (cron-compatible) |
| Watch mode | `./monitor.sh --watch` | Continuous 5s polling |
| Dashboard | `./monitor.sh --dashboard` | Status overview |

**Recovery logic:**
1. Check if `nginx` is active via `systemctl is-active`
2. If DOWN → log event → attempt `systemctl start nginx`
3. Wait 10 seconds, re-check
4. Repeat up to 3 times
5. If all attempts fail → write to `CRITICAL_ALERTS.log`

---

## Resilience Testing

### Test 1: Force Kill (Simulate Crash)

```bash
# Terminal 1: Start live monitor
sudo ./scripts/monitor.sh --watch

# Terminal 2: Kill nginx
sudo kill -9 $(cat /run/nginx.pid)
```

**Expected behavior:**
- Monitor detects DOWN within 5 seconds
- Logs: `[ERROR] [nginx] SERVICE IS DOWN — initiating recovery protocol`
- Restart attempt 1 → Success
- Logs: `[OK] [nginx] RECOVERED on attempt 1. New PID: XXXX`

### Test 2: Clean Stop

```bash
# Stop nginx
sudo systemctl stop nginx

# Watch monitor detect and recover it
tail -f /var/log/learnix/monitor.log
```

### Test 3: Exhaust All Retries (Advanced)

```bash
# In a loop script, keep killing nginx every 5s to exhaust retries
# Watch CRITICAL_ALERTS.log get written
watch -n1 "cat /var/log/learnix/CRITICAL_ALERTS.log 2>/dev/null || echo 'No critical alerts yet'"
```

---

## Logging Architecture

```
/var/log/learnix/
├── setup.log           ← setup.sh output (infra bootstrap)
├── harden.log          ← harden.sh output (security changes)
├── monitor.log         ← watchdog events (human-readable)
├── events.log          ← structured JSON events (parseable)
├── cron.log            ← cron execution output
├── health.log          ← daily health check output
├── alerts.log          ← warn+ from rsyslog (all services)
├── security.log        ← auth/ssh events via rsyslog
├── kernel.log          ← kernel messages via rsyslog
├── central.log         ← learnix-tagged app messages
├── master.log          ← everything (JSON format)
├── events.db           ← SQLite event database
└── CRITICAL_ALERTS.log ← unrecoverable service failures
```

**Logrotate:** Daily rotation, 7-day retention, compressed (.gz)

---

## Video Walkthrough Guide

> See [Video Flow](#) section below for the exact script to follow during recording.

### Recommended Tools
- **Screen recorder:** OBS Studio / SimpleScreenRecorder / Windows built-in (Win+G)
- **Terminal:** Split into 2 panes (use `tmux` or two terminal windows)
- **Optional:** `asciinema rec` for terminal-only recording

### Video Script (5–8 minutes)

**[0:00 – 0:30] Introduction**
```
"Hi, I'm Sabarish R, Track 2 Linux & DevOps intern at Learnix Labs.
In this walkthrough I'll demonstrate automated infrastructure setup,
system hardening, and resilience — specifically: killing a service,
watching it auto-recover, and proving it through logs."
```

**[0:30 – 2:00] Run setup.sh**
```bash
# Show directory structure first
ls -la learnix-devops/
cat learnix-devops/scripts/setup.sh   # briefly scroll through

# Run it
sudo ./learnix-devops/scripts/setup.sh
```
Point out: package installs, nginx starting, cron being configured, log dir created.

**[2:00 – 3:00] Run harden.sh**
```bash
sudo ./learnix-devops/scripts/harden.sh

# After: verify
sudo ufw status verbose
sudo fail2ban-client status
```

**[3:00 – 3:30] Show cron is live**
```bash
cat /etc/cron.d/learnix
tail -f /var/log/learnix/cron.log
# Wait 60 seconds — show a monitor entry appearing
```

**[3:30 – 5:00] RESILIENCE DEMO — The Key Part**

Split screen: monitor on left, kill command on right.

```bash
# Left terminal — start live watch
sudo ./learnix-devops/scripts/monitor.sh --watch

# Right terminal — kill nginx
sudo kill -9 $(cat /run/nginx.pid 2>/dev/null || systemctl show -p MainPID nginx | cut -d= -f2)
```

Watch left terminal show:
- `● RUNNING | nginx | PID: 1234` → then immediately →
- `✖ DOWN | nginx | Initiating recovery...`
- `[WARN] Recovery attempt 1/3`
- `[OK] RECOVERED. New PID: 5678`

**[5:00 – 6:00] Show the Logs**

```bash
# JSON event log
tail -20 /var/log/learnix/events.log

# Pretty print
cat /var/log/learnix/events.log | python3 -c "
import sys, json
for line in sys.stdin:
    try:
        d = json.loads(line.strip())
        print(f\"[{d['timestamp']}] {d['event']:25} → {d['message']}\")
    except: pass
"

# SQLite DB
sqlite3 /var/log/learnix/events.db "SELECT timestamp, event_type, message FROM events ORDER BY id DESC LIMIT 10;"
```

**[6:00 – 6:30] Dashboard + Health Check**

```bash
sudo ./learnix-devops/scripts/monitor.sh --dashboard

# Run health check manually (normally runs at 6 AM via cron)
sudo ./learnix-devops/scripts/health-check.sh
cat /var/log/learnix/health-report-$(date +%Y%m%d).txt
```

**[6:30 – 7:00] GitHub + Closing**

Show the GitHub repo, README, progress log. Close with:
```
"All scripts, configs, README, and progress log are in the public
repo. Links in the submission form."
```

---

## Security Hardening Checklist

| Control | Implemented | How to Verify |
|---------|-------------|---------------|
| Root SSH login disabled | ✔ | `grep PermitRootLogin /etc/ssh/sshd_config` |
| Max 3 SSH auth tries | ✔ | `grep MaxAuthTries /etc/ssh/sshd_config` |
| UFW firewall enabled | ✔ | `sudo ufw status verbose` |
| Only ports 22/80/443 open | ✔ | `sudo ufw status numbered` |
| Fail2Ban active | ✔ | `sudo fail2ban-client status` |
| SYN flood protection | ✔ | `sysctl net.ipv4.tcp_syncookies` |
| ASLR enabled | ✔ | `sysctl kernel.randomize_va_space` |
| IP forwarding disabled | ✔ | `sysctl net.ipv4.ip_forward` |
| /etc/shadow permissions | ✔ | `ls -l /etc/shadow` (should be 640) |
| Nginx security headers | ✔ | `curl -I http://localhost` |
| Nginx version hidden | ✔ | `curl -I http://localhost` (no Server version) |
| Audit logging active | ✔ | `auditctl -l` |
| Log rotation configured | ✔ | `cat /etc/logrotate.d/learnix` |

---

## Author

**Sabarish R**  
B.Tech CSBS, Panimalar Engineering College  
GitHub: [SabarishR08](https://github.com/SabarishR08)  
Portfolio: [sabarishr08.vercel.app](https://sabarishr08.vercel.app)

---

*Learnix Labs Internship Program — Track 2: Linux & DevOps | Weeks 3 & 4*
