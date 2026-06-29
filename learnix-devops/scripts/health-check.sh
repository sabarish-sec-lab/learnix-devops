#!/bin/bash
# =============================================================================
# health-check.sh — Learnix Labs DevOps Internship
# Author: Sabarish R | Track 2: Linux & DevOps
# Purpose: Daily system health report — logged and summarized
# =============================================================================

LOG_DIR="/var/log/learnix"
HEALTH_LOG="$LOG_DIR/health.log"
REPORT_FILE="$LOG_DIR/health-report-$(date +%Y%m%d).txt"

mkdir -p "$LOG_DIR"

ts() { date '+%Y-%m-%d %H:%M:%S'; }

log() {
    echo "[$(ts)] $*" | tee -a "$HEALTH_LOG"
}

separator() {
    echo "────────────────────────────────────────────" | tee -a "$REPORT_FILE"
}

# ─── Generate Report ─────────────────────────────────────────────────────────
{
echo "╔══════════════════════════════════════════════════════════╗"
echo "  Learnix Labs — Daily Health Report"
echo "  Generated: $(ts)"
echo "  Host: $(hostname)"
echo "╚══════════════════════════════════════════════════════════╝"
echo ""

separator
echo "SYSTEM UPTIME"
separator
uptime

echo ""
separator
echo "DISK USAGE"
separator
df -h

echo ""
separator
echo "MEMORY USAGE"
separator
free -h

echo ""
separator
echo "TOP 5 PROCESSES (by CPU)"
separator
ps aux --sort=-%cpu | head -6

echo ""
separator
echo "SERVICE STATUS"
separator
for svc in nginx rsyslog fail2ban cron ufw; do
    if systemctl is-active --quiet "$svc" 2>/dev/null; then
        echo "  ✔ $svc — RUNNING"
    else
        echo "  ✖ $svc — NOT RUNNING"
    fi
done

echo ""
separator
echo "FIREWALL RULES (UFW)"
separator
ufw status 2>/dev/null || echo "UFW not enabled"

echo ""
separator
echo "FAIL2BAN JAIL STATUS"
separator
fail2ban-client status 2>/dev/null || echo "Fail2ban not running"

echo ""
separator
echo "RECENT MONITOR EVENTS (last 20)"
separator
tail -20 "$LOG_DIR/events.log" 2>/dev/null || echo "No events yet."

echo ""
separator
echo "CRITICAL ALERTS"
separator
if [ -f "$LOG_DIR/CRITICAL_ALERTS.log" ]; then
    cat "$LOG_DIR/CRITICAL_ALERTS.log"
else
    echo "  None — system nominal."
fi

echo ""
echo "End of report. Full logs at: $LOG_DIR"

} > "$REPORT_FILE" 2>&1

log "Daily health report generated: $REPORT_FILE"
cat "$REPORT_FILE" >> "$HEALTH_LOG"
