#!/usr/bin/env bash
# health_check.sh - check disk, memory, load and key services on a Linux server.
# Writes one line per check to a log file and to syslog (journalctl -t health_check).
# Exit code: 0 = all checks OK, 1 = at least one check FAILED, 2 = usage error.
#
# Usage: health_check.sh [-c config_file] [-h]
set -uo pipefail

usage() {
  cat <<'USAGE'
Usage: health_check.sh [-c config_file] [-h]
  -c FILE  load settings from FILE (see health_check.conf.example)
  -h       show this help
Settings (config file or environment): DISK_WARN, MEM_WARN, SERVICES, LOG_FILE, EXCLUDE_MOUNTS
USAGE
}

# ---- defaults (override in the config file) ----
DISK_WARN=${DISK_WARN:-80}    # FAIL when a filesystem is this % full or more
MEM_WARN=${MEM_WARN:-90}      # FAIL when memory used is this % or more
SERVICES=${SERVICES:-auto}    # space-separated systemd units, or "auto"
LOG_FILE=${LOG_FILE:-/var/log/health_check.log}
EXCLUDE_MOUNTS=${EXCLUDE_MOUNTS:-}  # space-separated mount points to ignore, e.g. "/mnt/backup"

while getopts "c:h" opt; do
  case $opt in
    c) if [[ ! -r "$OPTARG" ]]; then echo "config file not readable: $OPTARG" >&2; exit 2; fi
       # shellcheck source=/dev/null
       source "$OPTARG" ;;
    h) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done

# Not root (or log dir not writable)? Log to the home folder instead of failing.
if ! touch "$LOG_FILE" 2>/dev/null; then
  LOG_FILE="$HOME/health_check.log"
fi

# "auto": the SSH service is "ssh" on Ubuntu/Debian and "sshd" on RHEL/Rocky/Amazon Linux;
# cron is "cron" on Ubuntu/Debian and "crond" on RHEL-family.
unit_exists() { systemctl list-unit-files "$1.service" "$1.socket" 2>/dev/null | grep -q "^$1\."; }
if [[ "$SERVICES" == "auto" ]]; then
  SERVICES=""
  # first name that exists wins (Ubuntu also has "sshd" as an alias of "ssh")
  for u in ssh sshd; do unit_exists "$u" && { SERVICES+="$u "; break; }; done
  for u in cron crond; do unit_exists "$u" && { SERVICES+="$u "; break; }; done
fi

HOST=$(uname -n)
FAIL=0
log() {
  local line
  line="$(date '+%Y-%m-%d %H:%M:%S') $HOST $1 $2"
  echo "$line" | tee -a "$LOG_FILE"
  command -v logger >/dev/null && logger -t health_check -- "$1 $2"
}
ok()   { log "OK  " "$1"; }
warn() { log "WARN" "$1"; }
bad()  { log "FAIL" "$1"; FAIL=1; }

# 1. Disk usage on each writable local filesystem.
#    Skips memory filesystems, snap/ISO images, container layers, network/host shares,
#    read-only mounts (always look "100% full") and anything in EXCLUDE_MOUNTS.
while read -r use mount; do
  pct=${use%\%}
  [[ "$pct" =~ ^[0-9]+$ ]] || continue
  awk -v m="$mount" '$2 == m && $4 ~ /(^|,)ro(,|$)/ {found=1} END {exit !found}' /proc/mounts && continue
  for ex in $EXCLUDE_MOUNTS; do [[ "$mount" == "$ex" || "$mount" == "$ex"/* ]] && continue 2; done
  if (( pct >= DISK_WARN )); then bad "disk $mount ${pct}% >= ${DISK_WARN}%"; else ok "disk $mount ${pct}%"; fi
done < <(df -P -x tmpfs -x devtmpfs -x squashfs -x overlay -x iso9660 -x 9p -x drvfs -x nfs -x nfs4 -x cifs -x fuse.sshfs 2>/dev/null | awk 'NR>1 {print $5, $6}')

# 2. Memory: uses MemAvailable, so Linux file cache is not counted as "used"
mem_pct=$(awk '/^MemTotal:/ {t=$2} /^MemAvailable:/ {a=$2} END {printf "%d", (t-a)*100/t}' /proc/meminfo)
if (( mem_pct >= MEM_WARN )); then bad "memory ${mem_pct}% >= ${MEM_WARN}%"; else ok "memory ${mem_pct}%"; fi

# 3. Load: 1-minute load average compared with the number of CPU cores
cores=$(nproc)
load1=$(cut -d' ' -f1 /proc/loadavg)
if awk -v l="$load1" -v c="$cores" 'BEGIN {exit !(l > c)}'; then
  bad "load $load1 > $cores cores"
else
  ok "load $load1 ($cores cores)"
fi

# 4. Services. On Ubuntu 24.04 ssh is socket-activated: ssh.socket active = SSH works.
if ! command -v systemctl >/dev/null || [[ ! -d /run/systemd/system ]]; then
  warn "systemd not running: service checks skipped"
else
  for svc in $SERVICES; do
    if systemctl is-active --quiet "$svc"; then
      ok "service $svc active"
    elif systemctl is-active --quiet "$svc.socket" 2>/dev/null; then
      ok "service $svc active (socket)"
    else
      bad "service $svc NOT active"
    fi
  done
fi

# 5. Reboot pending after patching (warning only, never fails the run)
if [[ -f /var/run/reboot-required ]]; then
  warn "reboot required after updates (Debian/Ubuntu)"
elif command -v needs-restarting >/dev/null && ! needs-restarting -r >/dev/null 2>&1; then
  warn "reboot required after updates (RHEL-family)"
fi

exit $FAIL
