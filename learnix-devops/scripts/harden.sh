#!/bin/bash
# =============================================================================
# harden.sh — Learnix Labs DevOps Internship | Weeks 3 & 4
# Author: Sabarish R | Track 2: Linux & DevOps
# Purpose: System hardening — security configuration
# =============================================================================

set -e

# ─── Colors ──────────────────────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

LOG_DIR="/var/log/learnix"
LOG_FILE="$LOG_DIR/harden.log"

log_info()    { local ts; ts=$(date '+%Y-%m-%d %H:%M:%S'); echo -e "${GREEN}[$ts] [INFO]${NC} $*"; echo "[$ts] [INFO] $*" >> "$LOG_FILE"; }
log_warn()    { local ts; ts=$(date '+%Y-%m-%d %H:%M:%S'); echo -e "${YELLOW}[$ts] [WARN]${NC} $*"; echo "[$ts] [WARN] $*" >> "$LOG_FILE"; }
log_section() { echo -e "\n${CYAN}══════════════════════════════════════${NC}"; echo -e "${CYAN}[STEP]${NC} $*"; echo -e "${CYAN}══════════════════════════════════════${NC}"; }

# ─── Pre-flight ──────────────────────────────────────────────────────────────
if [[ $EUID -ne 0 ]]; then
    echo -e "${RED}[ERROR]${NC} Must be run as root: sudo ./harden.sh"
    exit 1
fi

mkdir -p "$LOG_DIR"
touch "$LOG_FILE"

echo -e "${CYAN}"
echo "╔═══════════════════════════════════════════╗"
echo "║   Learnix Labs — System Hardening         ║"
echo "║   Track 2: Linux & DevOps | Sabarish R    ║"
echo "╚═══════════════════════════════════════════╝"
echo -e "${NC}"

# ─── 1. SSH Hardening ────────────────────────────────────────────────────────
harden_ssh() {
    log_section "Hardening SSH Configuration"

    SSH_CONFIG="/etc/ssh/sshd_config"
    SSH_BACKUP="/etc/ssh/sshd_config.bak.$(date +%Y%m%d)"

    # Backup original
    cp "$SSH_CONFIG" "$SSH_BACKUP"
    log_info "SSH config backed up to $SSH_BACKUP"

    # Apply hardening settings
    declare -A SSH_SETTINGS=(
        ["PermitRootLogin"]="no"
        ["PasswordAuthentication"]="yes"        # Keep yes for lab demo; set 'no' in prod
        ["X11Forwarding"]="no"
        ["MaxAuthTries"]="3"
        ["ClientAliveInterval"]="300"
        ["ClientAliveCountMax"]="2"
        ["LoginGraceTime"]="30"
        ["AllowAgentForwarding"]="no"
        ["AllowTcpForwarding"]="no"
        ["PermitEmptyPasswords"]="no"
        ["Protocol"]="2"
    )

    for key in "${!SSH_SETTINGS[@]}"; do
        value="${SSH_SETTINGS[$key]}"
        if grep -qE "^#?${key}" "$SSH_CONFIG"; then
            sed -i "s|^#\?${key}.*|${key} ${value}|" "$SSH_CONFIG"
        else
            echo "${key} ${value}" >> "$SSH_CONFIG"
        fi
        log_info "SSH: $key = $value"
    done

    # Reload SSH (not restart — keeps current sessions alive)
    systemctl reload sshd 2>/dev/null || systemctl reload ssh 2>/dev/null || true
    log_info "SSH service reloaded with hardened config."
}

# ─── 2. UFW Firewall ─────────────────────────────────────────────────────────
configure_firewall() {
    log_section "Configuring UFW Firewall"

    # Reset to clean state
    ufw --force reset >> "$LOG_FILE" 2>&1
    log_info "UFW reset to defaults."

    # Default policies
    ufw default deny incoming >> "$LOG_FILE" 2>&1
    ufw default allow outgoing >> "$LOG_FILE" 2>&1
    log_info "Default policy: DENY incoming, ALLOW outgoing."

    # Allow only necessary ports
    ufw allow 22/tcp comment 'SSH'      >> "$LOG_FILE" 2>&1
    ufw allow 80/tcp comment 'HTTP'     >> "$LOG_FILE" 2>&1
    ufw allow 443/tcp comment 'HTTPS'   >> "$LOG_FILE" 2>&1
    log_info "Ports opened: 22 (SSH), 80 (HTTP), 443 (HTTPS)"

    # Enable UFW
    ufw --force enable >> "$LOG_FILE" 2>&1
    log_info "UFW firewall enabled."

    ufw status verbose | tee -a "$LOG_FILE"
}

# ─── 3. Fail2Ban Configuration ───────────────────────────────────────────────
configure_fail2ban() {
    log_section "Configuring Fail2Ban (Brute-Force Protection)"

    # Write local jail config
    cat > /etc/fail2ban/jail.local << 'FAIL2BAN'
[DEFAULT]
# Ban IPs for 1 hour after 3 failed attempts in 10 minutes
bantime  = 3600
findtime = 600
maxretry = 3
backend  = auto
destemail = root@localhost
action = %(action_mwl)s

[sshd]
enabled  = true
port     = ssh
logpath  = %(sshd_log)s
backend  = %(sshd_backend)s
maxretry = 3

[nginx-http-auth]
enabled  = true
port     = http,https
logpath  = %(nginx_error_log)s
maxretry = 3

[nginx-limit-req]
enabled  = true
port     = http,https
logpath  = %(nginx_error_log)s
maxretry = 5
FAIL2BAN

    systemctl enable fail2ban >> "$LOG_FILE" 2>&1
    systemctl restart fail2ban >> "$LOG_FILE" 2>&1
    log_info "Fail2Ban configured: ban 1hr after 3 failed attempts."
    log_info "Active jails: sshd, nginx-http-auth, nginx-limit-req"
}

# ─── 4. Kernel Parameter Hardening (sysctl) ──────────────────────────────────
harden_kernel() {
    log_section "Hardening Kernel Parameters (sysctl)"

    SYSCTL_FILE="/etc/sysctl.d/99-learnix-harden.conf"

    cat > "$SYSCTL_FILE" << 'SYSCTL'
# ── Learnix Labs Kernel Hardening ──────────────────────────────
# Disable IP source routing
net.ipv4.conf.all.accept_source_route = 0
net.ipv6.conf.all.accept_source_route = 0

# Disable ICMP redirect acceptance
net.ipv4.conf.all.accept_redirects = 0
net.ipv6.conf.all.accept_redirects = 0
net.ipv4.conf.all.send_redirects = 0

# Enable SYN flood protection
net.ipv4.tcp_syncookies = 1
net.ipv4.tcp_max_syn_backlog = 2048
net.ipv4.tcp_synack_retries = 2

# Log suspicious packets
net.ipv4.conf.all.log_martians = 1

# Disable IP forwarding (not a router)
net.ipv4.ip_forward = 0

# Restrict core dumps
fs.suid_dumpable = 0

# Randomize virtual address space (ASLR)
kernel.randomize_va_space = 2

# Restrict access to kernel logs
kernel.dmesg_restrict = 1
SYSCTL

    # Apply immediately
    sysctl -p "$SYSCTL_FILE" >> "$LOG_FILE" 2>&1
    log_info "Kernel hardening parameters applied."
}

# ─── 5. File Permission Hardening ────────────────────────────────────────────
harden_file_permissions() {
    log_section "Hardening File Permissions"

    declare -A PERMS=(
        ["/etc/passwd"]="644"
        ["/etc/shadow"]="640"
        ["/etc/group"]="644"
        ["/etc/gshadow"]="640"
        ["/etc/ssh/sshd_config"]="600"
        ["/var/log/learnix"]="750"
        ["/opt/learnix"]="755"
    )

    for path in "${!PERMS[@]}"; do
        perm="${PERMS[$path]}"
        if [ -e "$path" ]; then
            chmod "$perm" "$path" 2>/dev/null || true
            log_info "chmod $perm $path"
        fi
    done

    # Restrict /tmp
    mount -o remount,noexec,nosuid /tmp 2>/dev/null || log_warn "/tmp remount skipped (may not apply in container/VM)"

    log_info "File permissions hardened."
}

# ─── 6. Disable Unused Services ──────────────────────────────────────────────
disable_unused_services() {
    log_section "Disabling Unused Services"

    UNUSED_SERVICES=(
        "bluetooth"
        "cups"
        "avahi-daemon"
        "rpcbind"
    )

    for svc in "${UNUSED_SERVICES[@]}"; do
        if systemctl list-unit-files | grep -q "^${svc}"; then
            systemctl disable --now "$svc" >> "$LOG_FILE" 2>&1 || true
            log_info "Disabled: $svc"
        else
            log_warn "$svc not found — skipping."
        fi
    done
}

# ─── 7. Auditd / Accounting ──────────────────────────────────────────────────
setup_audit_logging() {
    log_section "Setting Up Audit Logging"

    if ! command -v auditd &>/dev/null; then
        apt-get install -y auditd audispd-plugins >> "$LOG_FILE" 2>&1 || {
            log_warn "auditd install failed — skipping audit setup."
            return
        }
    fi

    # Add audit rules for sensitive files
    cat > /etc/audit/rules.d/learnix.rules << 'AUDIT'
# Monitor sensitive file access
-w /etc/passwd -p wa -k passwd_changes
-w /etc/shadow -p wa -k shadow_changes
-w /etc/ssh/sshd_config -p wa -k sshd_config_changes
-w /var/log/learnix -p wa -k learnix_log_access
-w /opt/learnix -p wa -k learnix_scripts

# Monitor privilege escalation
-w /usr/bin/sudo -p x -k sudo_use
-w /bin/su -p x -k su_use
AUDIT

    systemctl enable auditd >> "$LOG_FILE" 2>&1
    systemctl restart auditd >> "$LOG_FILE" 2>&1 || true
    log_info "Audit logging configured for sensitive files and privilege escalation."
}

# ─── 8. Nginx Security Headers ───────────────────────────────────────────────
harden_nginx() {
    log_section "Adding Nginx Security Headers"

    NGINX_SECURITY="/etc/nginx/conf.d/security-headers.conf"

    cat > "$NGINX_SECURITY" << 'NGINX'
# ── Learnix Security Headers ──────────────────────────
add_header X-Frame-Options "SAMEORIGIN" always;
add_header X-XSS-Protection "1; mode=block" always;
add_header X-Content-Type-Options "nosniff" always;
add_header Referrer-Policy "no-referrer-when-downgrade" always;
add_header Content-Security-Policy "default-src 'self';" always;
add_header Strict-Transport-Security "max-age=31536000; includeSubDomains" always;

# Hide nginx version
server_tokens off;
NGINX

    nginx -t >> "$LOG_FILE" 2>&1 && systemctl reload nginx
    log_info "Nginx security headers applied and service reloaded."
}

# ─── Summary ─────────────────────────────────────────────────────────────────
print_summary() {
    log_section "Hardening Complete — Summary"

    echo -e "\n${GREEN}✔ System Hardening Applied Successfully${NC}\n"

    echo -e "${CYAN}Hardening Checklist:${NC}"
    echo -e "  ${GREEN}✔${NC} SSH: Root login disabled, max 3 auth tries"
    echo -e "  ${GREEN}✔${NC} UFW Firewall: Only ports 22, 80, 443 open"
    echo -e "  ${GREEN}✔${NC} Fail2Ban: 3-strike ban on SSH + Nginx"
    echo -e "  ${GREEN}✔${NC} Kernel: SYN flood protection, ASLR, no IP forwarding"
    echo -e "  ${GREEN}✔${NC} File Permissions: /etc/shadow, sshd_config locked down"
    echo -e "  ${GREEN}✔${NC} Nginx: Security headers, version token hidden"
    echo -e "  ${GREEN}✔${NC} Audit Logging: Sensitive file access monitored"

    echo -e "\n${CYAN}Verify with:${NC}"
    echo -e "  ufw status verbose"
    echo -e "  fail2ban-client status"
    echo -e "  sysctl -a | grep syncookies"
    echo ""
    log_info "Hardening completed at $(date '+%Y-%m-%d %H:%M:%S')"
}

# ─── Main ────────────────────────────────────────────────────────────────────
main() {
    harden_ssh
    configure_firewall
    configure_fail2ban
    harden_kernel
    harden_file_permissions
    disable_unused_services
    setup_audit_logging
    harden_nginx
    print_summary
}

main "$@"
