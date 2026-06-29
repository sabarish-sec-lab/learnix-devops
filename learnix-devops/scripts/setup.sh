#!/bin/bash
# =============================================================================
# setup.sh — Learnix Labs DevOps Internship | Weeks 3 & 4
# Author: Sabarish R | Track 2: Linux & DevOps
# Purpose: Automated core infrastructure setup
# =============================================================================

set -e  # Exit immediately on any error

# ─── Colors for output ───────────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

# ─── Logging Setup ───────────────────────────────────────────────────────────
LOG_DIR="/var/log/learnix"
LOG_FILE="$LOG_DIR/setup.log"
PROGRESS_LOG="$(dirname "$0")/../progress-log.md"

log() {
    local level=$1
    shift
    local message="$*"
    local timestamp
    timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    echo -e "${CYAN}[$timestamp]${NC} ${level} $message"
    echo "[$timestamp] $level $message" >> "$LOG_FILE" 2>/dev/null || true
}

log_info()    { log "${GREEN}[INFO]${NC}" "$@"; }
log_warn()    { log "${YELLOW}[WARN]${NC}" "$@"; }
log_error()   { log "${RED}[ERROR]${NC}" "$@"; }
log_section() { echo -e "\n${CYAN}══════════════════════════════════════${NC}"; log "${CYAN}[STEP]${NC}" "$@"; echo -e "${CYAN}══════════════════════════════════════${NC}"; }

# ─── Pre-flight Check ────────────────────────────────────────────────────────
preflight_check() {
    log_section "Running Pre-flight Checks"

    if [[ $EUID -ne 0 ]]; then
        log_error "This script must be run as root. Use: sudo ./setup.sh"
        exit 1
    fi

    log_info "Root privileges confirmed."

    # Check internet connectivity
    if ! ping -c 1 google.com &>/dev/null; then
        log_warn "No internet connectivity detected. Package installs may fail."
    else
        log_info "Internet connectivity confirmed."
    fi

    log_info "Pre-flight checks passed."
}

# ─── Create Log Directory ────────────────────────────────────────────────────
init_logging() {
    log_section "Initializing Centralized Logging"

    mkdir -p "$LOG_DIR"
    touch "$LOG_FILE"
    chmod 755 "$LOG_DIR"
    chmod 644 "$LOG_FILE"

    log_info "Log directory created: $LOG_DIR"
    log_info "Log file initialized: $LOG_FILE"
}

# ─── System Update ───────────────────────────────────────────────────────────
update_system() {
    log_section "Updating System Packages"

    apt-get update -y >> "$LOG_FILE" 2>&1
    apt-get upgrade -y >> "$LOG_FILE" 2>&1

    log_info "System packages updated successfully."
}

# ─── Install Required Packages ───────────────────────────────────────────────
install_packages() {
    log_section "Installing Required Packages"

    PACKAGES=(
        nginx          # Web server (our monitored service)
        rsyslog        # System logging daemon
        fail2ban       # Brute-force protection
        ufw            # Uncomplicated Firewall
        curl           # HTTP client
        wget           # File downloader
        net-tools      # ifconfig, netstat
        htop           # Process monitor
        logrotate      # Log rotation
        cron           # Scheduled tasks
    )

    for pkg in "${PACKAGES[@]}"; do
        if dpkg -l "$pkg" &>/dev/null; then
            log_info "$pkg is already installed — skipping."
        else
            log_info "Installing $pkg..."
            apt-get install -y "$pkg" >> "$LOG_FILE" 2>&1
            log_info "$pkg installed successfully."
        fi
    done
}

# ─── Create Learnix System User ──────────────────────────────────────────────
create_users() {
    log_section "Creating System User"

    if id "learnix" &>/dev/null; then
        log_warn "User 'learnix' already exists — skipping creation."
    else
        useradd -m -s /bin/bash -c "Learnix Service Account" learnix
        log_info "User 'learnix' created."
    fi

    # Create learnix working directories
    mkdir -p /home/learnix/{apps,backups,scripts}
    chown -R learnix:learnix /home/learnix/
    log_info "Learnix home directories initialized."
}

# ─── Configure Nginx ─────────────────────────────────────────────────────────
configure_nginx() {
    log_section "Configuring Nginx Web Server"

    # Enable and start nginx
    systemctl enable nginx >> "$LOG_FILE" 2>&1
    systemctl start nginx

    # Create a simple status page
    cat > /var/www/html/index.html << 'HTML'
<!DOCTYPE html>
<html>
<head><title>Learnix DevOps — Infra Live</title></head>
<body style="font-family:monospace;background:#111;color:#0f0;padding:2rem;">
  <h1>&#x2714; Learnix Infrastructure Online</h1>
  <p>Server is running. Monitoring active.</p>
  <p>Internship Track: Linux &amp; DevOps | Sabarish R</p>
</body>
</html>
HTML

    log_info "Nginx configured and started."
    log_info "Status page deployed at /var/www/html/index.html"
}

# ─── Configure rsyslog for Central Logging ───────────────────────────────────
configure_rsyslog() {
    log_section "Configuring Central Logging (rsyslog)"

    # Copy our custom rsyslog config
    cp "$(dirname "$0")/../configs/rsyslog-learnix.conf" /etc/rsyslog.d/50-learnix.conf

    systemctl restart rsyslog >> "$LOG_FILE" 2>&1
    systemctl enable rsyslog >> "$LOG_FILE" 2>&1

    log_info "rsyslog configured with Learnix central logging rules."
}

# ─── Configure Logrotate ─────────────────────────────────────────────────────
configure_logrotate() {
    log_section "Configuring Log Rotation"

    cat > /etc/logrotate.d/learnix << 'LOGROTATE'
/var/log/learnix/*.log {
    daily
    missingok
    rotate 7
    compress
    delaycompress
    notifempty
    create 644 root root
    sharedscripts
    postrotate
        systemctl reload rsyslog > /dev/null 2>&1 || true
    endscript
}
LOGROTATE

    log_info "Log rotation configured (daily, 7-day retention, compressed)."
}

# ─── Set Up Cron Jobs ────────────────────────────────────────────────────────
configure_cron() {
    log_section "Configuring Scheduled Tasks (Cron)"

    CRON_FILE="/etc/cron.d/learnix"

    cat > "$CRON_FILE" << 'CRON'
# Learnix Labs DevOps — Scheduled Tasks
# Sabarish R | Track 2

# Run watchdog monitor every minute
* * * * * root /opt/learnix/monitor.sh >> /var/log/learnix/cron.log 2>&1

# Daily system health check at 6 AM
0 6 * * * root /opt/learnix/health-check.sh >> /var/log/learnix/health.log 2>&1
CRON

    chmod 644 "$CRON_FILE"

    # Deploy scripts to /opt/learnix
    mkdir -p /opt/learnix
    cp "$(dirname "$0")/monitor.sh" /opt/learnix/monitor.sh
    chmod +x /opt/learnix/monitor.sh

    log_info "Cron jobs configured. Monitor runs every minute."
}

# ─── Data Persistence Setup ──────────────────────────────────────────────────
setup_data_persistence() {
    log_section "Setting Up Data Persistence"

    # Backup directory with timestamp structure
    BACKUP_BASE="/var/backups/learnix"
    mkdir -p "$BACKUP_BASE"

    # Initial config snapshot
    SNAPSHOT_DIR="$BACKUP_BASE/initial-$(date +%Y%m%d-%H%M%S)"
    mkdir -p "$SNAPSHOT_DIR"

    # Snapshot key config files
    cp /etc/nginx/nginx.conf "$SNAPSHOT_DIR/" 2>/dev/null || true
    cp /etc/rsyslog.conf "$SNAPSHOT_DIR/" 2>/dev/null || true
    cp /etc/fail2ban/jail.conf "$SNAPSHOT_DIR/" 2>/dev/null || true

    log_info "Initial configuration snapshot saved to: $SNAPSHOT_DIR"

    # Setup SQLite for persistence tracking (lightweight, no extra deps)
    if command -v sqlite3 &>/dev/null; then
        sqlite3 /var/log/learnix/events.db << 'SQL'
CREATE TABLE IF NOT EXISTS events (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    timestamp TEXT NOT NULL,
    event_type TEXT NOT NULL,
    service TEXT NOT NULL,
    message TEXT NOT NULL,
    pid INTEGER
);
SQL
        log_info "SQLite event database initialized at /var/log/learnix/events.db"
    else
        log_warn "sqlite3 not found — skipping DB init. JSON logs will be used instead."
    fi
}

# ─── Final Status Report ─────────────────────────────────────────────────────
print_summary() {
    log_section "Setup Complete — Summary"

    echo -e "\n${GREEN}✔ Infrastructure Setup Successful${NC}\n"

    echo -e "${CYAN}Services Running:${NC}"
    for svc in nginx rsyslog fail2ban cron; do
        if systemctl is-active --quiet "$svc"; then
            echo -e "  ${GREEN}✔${NC} $svc"
        else
            echo -e "  ${RED}✗${NC} $svc (not running)"
        fi
    done

    echo -e "\n${CYAN}Key Paths:${NC}"
    echo -e "  Logs         → $LOG_DIR"
    echo -e "  Backups      → /var/backups/learnix"
    echo -e "  Monitor      → /opt/learnix/monitor.sh"
    echo -e "  Cron Jobs    → /etc/cron.d/learnix"

    echo -e "\n${CYAN}Next Steps:${NC}"
    echo -e "  1. Run: sudo ./scripts/harden.sh"
    echo -e "  2. Run: sudo ./scripts/monitor.sh"
    echo -e "  3. Test resilience: sudo systemctl stop nginx && watch -n1 systemctl status nginx"

    echo ""
    log_info "Setup completed at $(date '+%Y-%m-%d %H:%M:%S')"
}

# ─── Main Entrypoint ─────────────────────────────────────────────────────────
main() {
    echo -e "${CYAN}"
    echo "╔═══════════════════════════════════════════╗"
    echo "║   Learnix Labs — Infrastructure Setup     ║"
    echo "║   Track 2: Linux & DevOps | Sabarish R    ║"
    echo "╚═══════════════════════════════════════════╝"
    echo -e "${NC}"

    preflight_check
    init_logging
    update_system
    install_packages
    create_users
    configure_nginx
    configure_rsyslog
    configure_logrotate
    configure_cron
    setup_data_persistence
    print_summary
}

main "$@"
