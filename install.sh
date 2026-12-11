#!/usr/bin/env bash
# Installs health_check: script, config, cron job, log rotation. Run with: sudo ./install.sh
set -euo pipefail
if [[ $EUID -ne 0 ]]; then echo "Run as root: sudo ./install.sh" >&2; exit 1; fi
cd "$(dirname "$0")"

install -m 0755 health_check.sh /usr/local/bin/health_check.sh
if [[ -f /etc/health_check.conf ]]; then
  echo "Keeping existing /etc/health_check.conf"
else
  install -m 0644 health_check.conf.example /etc/health_check.conf
fi
install -m 0644 cron/health_check.cron /etc/cron.d/health_check
install -m 0644 cron/logrotate.health_check /etc/logrotate.d/health_check

# cron must be installed and running for the schedule to work
if ! systemctl is-active --quiet cron 2>/dev/null && ! systemctl is-active --quiet crond 2>/dev/null; then
  echo "WARNING: cron is not running. Ubuntu: sudo apt install -y cron; RHEL/Rocky: sudo dnf install -y cronie && sudo systemctl enable --now crond"
fi

echo "Installed. Test it now:"
echo "  sudo /usr/local/bin/health_check.sh -c /etc/health_check.conf; echo \"exit code: \$?\""
