# Progress Log — Learnix Labs DevOps Internship
**Track:** Linux & DevOps  
**Intern:** Sabarish R  
**Weeks:** 3 & 4 (Final Phase)

---

## Week 3 — Infrastructure & Hardening

### Day 1 — Project Scaffolding
- [x] Created project directory structure (`scripts/`, `configs/`, `logs/`)
- [x] Initialized Git repo with `.gitignore`
- [x] Drafted architecture plan and README skeleton

### Day 2 — Core Infrastructure (setup.sh)
- [x] Wrote `setup.sh` with automated package installation
- [x] Configured Nginx as the monitored web service
- [x] Set up `/var/log/learnix` centralized log directory
- [x] Deployed SQLite event database for persistence
- [x] Configured cron job for watchdog (every minute)

### Day 3 — System Hardening (harden.sh)
- [x] SSH hardening: disabled root login, limited auth tries
- [x] UFW firewall: deny all incoming except 22, 80, 443
- [x] Fail2Ban: configured 3-strike ban for SSH and Nginx
- [x] Kernel sysctl: SYN flood protection, ASLR, no IP forwarding
- [x] File permissions: locked down `/etc/shadow`, `sshd_config`
- [x] Nginx security headers: X-Frame-Options, CSP, HSTS

### Day 4 — Central Logging (rsyslog)
- [x] Wrote `rsyslog-learnix.conf` with multiple log channels
- [x] Logs: `central.log`, `security.log`, `alerts.log`, `master.log` (JSON)
- [x] Configured `logrotate` (daily, 7-day retention, compressed)
- [x] Verified log ingestion for Nginx and SSH events

---

## Week 4 — Resilience Proof & Documentation

### Day 5 — Watchdog Monitor (monitor.sh)
- [x] Wrote `monitor.sh` with single-check mode (cron-compatible)
- [x] Implemented `--watch` mode: 5s interval live monitoring
- [x] Auto-recovery: up to 3 restart attempts with cooldown
- [x] Structured JSON event log at `/var/log/learnix/events.log`
- [x] Dashboard mode: `--dashboard` flag for live status view

### Day 6 — Resilience Testing
- [x] Test 1: `sudo kill -9 <nginx_pid>` → monitor detected within 5s
- [x] Test 2: `sudo systemctl stop nginx` → auto-recovery triggered
- [x] Test 3: All 3 recovery attempts exhausted → CRITICAL_ALERTS.log written
- [x] Verified recovery log entries in `events.log` and SQLite DB

### Day 7 — Health Check & Cron
- [x] Wrote `health-check.sh` for daily system report
- [x] Cron runs: monitor every minute, health check at 6 AM daily
- [x] Validated cron execution via `/var/log/learnix/cron.log`

### Day 8 — Documentation & Video
- [x] Wrote `README.md` with full architecture documentation
- [x] Verified all scripts run cleanly on fresh Ubuntu 22.04
- [x] Recorded video walkthrough (failure → recovery → logs)
- [x] Final review and GitHub push

---

## Issues & Resolutions

| Issue | Resolution |
|-------|-----------|
| `auditd` not available on minimal Ubuntu | Added conditional install check |
| `/tmp` remount fails in Docker containers | Added `|| true` guard |
| SQLite not pre-installed on some distros | Fallback to JSON-only event log |
| `sshd` vs `ssh` service name varies by distro | Added fallback `|| systemctl reload ssh` |

---

## Key Commands Reference

```bash
# Run setup
sudo ./scripts/setup.sh

# Run hardening
sudo ./scripts/harden.sh

# One-time monitor check
sudo ./scripts/monitor.sh

# Live watch mode (for demo)
sudo ./scripts/monitor.sh --watch

# Show dashboard
sudo ./scripts/monitor.sh --dashboard

# Tail all logs live
tail -f /var/log/learnix/*.log

# View structured events
cat /var/log/learnix/events.log | python3 -m json.tool
```
