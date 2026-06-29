#!/bin/bash
# =============================================================================
# monitor.sh — Learnix Labs DevOps Internship | Weeks 3 & 4
# Author: Sabarish R | Track 2: Linux & DevOps
# Purpose: Watchdog — detect service failure, auto-recover, log everything
# =============================================================================
# This is the CORE resilience proof script.
# It runs every minute via cron AND can be run manually in --watch mode.
# =============================================================================

# ─── Configuration ───────────────────────────────────────────────────────────
MONITORED_SERVICE="nginx"          # Service to watch
LOG_DIR="/var/log/learnix"
MONITOR_LOG="$LOG_DIR/monitor.log"
EVENT_LOG="$LOG_DIR/events.log"
MAX_RESTART_ATTEMPTS=3             # Max restarts before alerting
RESTART_COOLDOWN=10                # Seconds to wait between restarts

# ─── Colors ──────────────────────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m'

# ─── Logging Functions ───────────────────────────────────────────────────────
mkdir -p "$LOG_DIR"
touch "$MONITOR_LOG" "$EVENT_LOG"

log() {
    local level="$1"; shift
    local msg="$*"
    local ts
    ts=$(date '+%Y-%m-%d %H:%M:%S')
    echo -e "${CYAN}[$ts]${NC} [$level] $msg"
    echo "[$ts] [$level] $msg" >> "$MONITOR_LOG"
}

log_event() {
    local event_type="$1"
    local service="$2"
    local message="$3"
    local pid="$4"
    local ts
    ts=$(date '+%Y-%m-%d %H:%M:%S')
    
    # Structured JSON event log (parseable)
    echo "{\"timestamp\":\"$ts\",\"event\":\"$event_type\",\"service\":\"$service\",\"message\":\"$message\",\"pid\":\"$pid\"}" >> "$EVENT_LOG"
    
    # If SQLite available, persist to DB too
    if command -v sqlite3 &>/dev/null && [ -f "$LOG_DIR/events.db" ]; then
        sqlite3 "$LOG_DIR/events.db" \
            "INSERT INTO events (timestamp, event_type, service, message, pid) VALUES ('$ts','$event_type','$service','$message','$pid');" 2>/dev/null || true
    fi
}

log_info()  { log "INFO " "$@"; }
log_warn()  { log "WARN " "$@"; }
log_error() { log "ERROR" "$@"; }
log_ok()    { log " OK  " "$@"; }

# ─── Check if Service is Running ─────────────────────────────────────────────
is_service_running() {
    systemctl is-active --quiet "$MONITORED_SERVICE"
    return $?
}

# ─── Get Service PID ─────────────────────────────────────────────────────────
get_service_pid() {
    systemctl show -p MainPID "$MONITORED_SERVICE" 2>/dev/null | cut -d= -f2
}

# ─── Attempt Service Recovery ────────────────────────────────────────────────
attempt_recovery() {
    local attempt=$1
    log_warn "Recovery attempt $attempt/$MAX_RESTART_ATTEMPTS for $MONITORED_SERVICE..."

    systemctl start "$MONITORED_SERVICE" >> "$MONITOR_LOG" 2>&1
    sleep "$RESTART_COOLDOWN"

    if is_service_running; then
        local new_pid
        new_pid=$(get_service_pid)
        log_ok "[$MONITORED_SERVICE] RECOVERED on attempt $attempt. New PID: $new_pid"
        log_event "RECOVERY_SUCCESS" "$MONITORED_SERVICE" "Service recovered on attempt $attempt" "$new_pid"
        return 0
    else
        log_error "Recovery attempt $attempt FAILED for $MONITORED_SERVICE"
        log_event "RECOVERY_FAILED" "$MONITORED_SERVICE" "Recovery attempt $attempt failed" "0"
        return 1
    fi
}

# ─── Handle Service Down ─────────────────────────────────────────────────────
handle_service_down() {
    log_error "[$MONITORED_SERVICE] SERVICE IS DOWN — initiating recovery protocol"
    log_event "SERVICE_DOWN" "$MONITORED_SERVICE" "Service detected as not running" "0"

    # Show last few lines of service log for diagnosis
    log_warn "Last 5 lines of $MONITORED_SERVICE journal:"
    journalctl -u "$MONITORED_SERVICE" -n 5 --no-pager 2>/dev/null | tee -a "$MONITOR_LOG" || true

    # Attempt restarts
    local recovered=false
    for attempt in $(seq 1 $MAX_RESTART_ATTEMPTS); do
        if attempt_recovery "$attempt"; then
            recovered=true
            break
        fi
        log_warn "Waiting before next attempt..."
    done

    if ! $recovered; then
        log_error "[$MONITORED_SERVICE] CRITICAL: All $MAX_RESTART_ATTEMPTS recovery attempts failed!"
        log_event "CRITICAL_FAILURE" "$MONITORED_SERVICE" "All recovery attempts exhausted" "0"
        
        # Alert: write a flag file so other tools can detect critical failure
        echo "$(date '+%Y-%m-%d %H:%M:%S') — $MONITORED_SERVICE unrecoverable" >> "$LOG_DIR/CRITICAL_ALERTS.log"
        
        # In production, you'd send an email/Slack alert here
        logger -t learnix-monitor "CRITICAL: $MONITORED_SERVICE failed to recover after $MAX_RESTART_ATTEMPTS attempts"
    fi
}

# ─── Single-Run Check (used by cron) ─────────────────────────────────────────
single_check() {
    local pid
    pid=$(get_service_pid)

    if is_service_running; then
        log_ok "[$MONITORED_SERVICE] Running. PID: $pid"
        log_event "HEALTH_CHECK" "$MONITORED_SERVICE" "Service healthy" "$pid"
    else
        handle_service_down
    fi
}

# ─── Watch Mode (continuous — for live demo in video) ────────────────────────
watch_mode() {
    echo -e "${BOLD}${CYAN}"
    echo "╔═══════════════════════════════════════════════════════════════╗"
    echo "║    Learnix Labs — Live Service Monitor                        ║"
    echo "║    Watching: $MONITORED_SERVICE | Interval: 5s                           ║"
    echo "║    Ctrl+C to exit                                             ║"
    echo "╚═══════════════════════════════════════════════════════════════╝"
    echo -e "${NC}"

    local check_count=0

    while true; do
        check_count=$((check_count + 1))
        local pid
        pid=$(get_service_pid)

        echo -e "\n${CYAN}━━━ Check #$check_count @ $(date '+%H:%M:%S') ━━━━━━━━━━━━━━━━━━━━━━━${NC}"

        if is_service_running; then
            echo -e "  ${GREEN}● RUNNING${NC} | Service: ${BOLD}$MONITORED_SERVICE${NC} | PID: ${YELLOW}$pid${NC}"
            log_ok "[$MONITORED_SERVICE] Healthy. PID: $pid"
        else
            echo -e "  ${RED}✖ DOWN${NC}    | Service: ${BOLD}$MONITORED_SERVICE${NC} | Initiating recovery..."
            handle_service_down
        fi

        echo -e "  ${CYAN}Log:${NC} tail -f $MONITOR_LOG"
        echo -e "  ${CYAN}Events:${NC} tail -f $EVENT_LOG"

        sleep 5
    done
}

# ─── Display Live Logs (bonus helper for video demo) ─────────────────────────
show_dashboard() {
    clear
    echo -e "${BOLD}${CYAN}━━━ Learnix Monitor Dashboard ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo ""
    echo -e "${YELLOW}[ Service Status ]${NC}"
    systemctl status "$MONITORED_SERVICE" --no-pager -l 2>/dev/null | head -20
    echo ""
    echo -e "${YELLOW}[ Last 10 Monitor Events ]${NC}"
    tail -10 "$EVENT_LOG" 2>/dev/null | python3 -c "
import sys, json
for line in sys.stdin:
    try:
        d = json.loads(line.strip())
        status = '\033[92m✔\033[0m' if 'HEALTH' in d['event'] or 'SUCCESS' in d['event'] else '\033[91m✖\033[0m'
        print(f\"  {status} [{d['timestamp']}] {d['event']:20} → {d['message']}\")
    except:
        print(f'  {line.strip()}')
" 2>/dev/null || tail -10 "$EVENT_LOG"
    echo ""
    echo -e "${YELLOW}[ Firewall Status ]${NC}"
    ufw status 2>/dev/null | head -10 || echo "UFW not configured yet."
    echo ""
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
}

# ─── Parse Args ──────────────────────────────────────────────────────────────
case "${1:-}" in
    --watch|-w)
        watch_mode
        ;;
    --dashboard|-d)
        show_dashboard
        ;;
    --help|-h)
        echo "Usage: $0 [--watch | --dashboard | --help]"
        echo "  (no args)     Single check — used by cron"
        echo "  --watch, -w   Continuous live monitoring (5s interval)"
        echo "  --dashboard   Show current status dashboard"
        ;;
    *)
        single_check
        ;;
esac
