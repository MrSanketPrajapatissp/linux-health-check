#!/usr/bin/env bash
# health_check.sh - check disk, memory, load and key services; log results, exit non-zero on failure.
# Usage: health_check.sh [-c config_file]
set -uo pipefail

DISK_WARN=${DISK_WARN:-80}          # % used per filesystem
MEM_WARN=${MEM_WARN:-90}            # % memory used
SERVICES=${SERVICES:-"sshd cron"}   # systemd units that must be active
LOG_FILE=${LOG_FILE:-/var/log/health_check.log}

while getopts "c:" opt; do
  case $opt in
    c) # shellcheck source=/dev/null
       source "$OPTARG" ;;
    *) echo "usage: $0 [-c config]"; exit 2 ;;
  esac
done

FAIL=0
ts() { date '+%Y-%m-%d %H:%M:%S'; }
log() { echo "$(ts) $(hostname) $1 $2" | tee -a "$LOG_FILE"; }
ok()   { log "OK  " "$1"; }
bad()  { log "FAIL" "$1"; FAIL=1; }

# 1. Disk usage per real filesystem
while read -r use mount; do
  pct=${use%\%}
  if (( pct >= DISK_WARN )); then bad "disk $mount ${pct}% >= ${DISK_WARN}%"; else ok "disk $mount ${pct}%"; fi
done < <(df -P -x tmpfs -x devtmpfs -x squashfs -x overlay | awk 'NR>1 {print $5, $6}')

# 2. Memory (uses 'available', not 'free', so page cache is not counted as used)
mem_pct=$(awk '/MemTotal/ {t=$2} /MemAvailable/ {a=$2} END {printf "%d", (t-a)*100/t}' /proc/meminfo)
if (( mem_pct >= MEM_WARN )); then bad "memory ${mem_pct}% >= ${MEM_WARN}%"; else ok "memory ${mem_pct}%"; fi

# 3. Load average vs CPU count
cores=$(nproc)
load1=$(cut -d' ' -f1 /proc/loadavg)
if awk -v l="$load1" -v c="$cores" 'BEGIN {exit !(l > c)}'; then bad "load $load1 > $cores cores"; else ok "load $load1 ($cores cores)"; fi

# 4. Services
for svc in $SERVICES; do
  if systemctl is-active --quiet "$svc"; then ok "service $svc active"; else bad "service $svc NOT active"; fi
done

# 5. Pending reboot after patching (Debian/Ubuntu marker; RHEL uses needs-restarting)
if [[ -f /var/run/reboot-required ]]; then log "WARN" "reboot required after updates"; fi

exit $FAIL
