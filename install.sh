#!/usr/bin/env bash
# Install the health check, its config, cron job and log rotation. Run as root.
set -euo pipefail
cd "$(dirname "$0")"
install -m 0755 health_check.sh /usr/local/bin/health_check.sh
[[ -f /etc/health_check.conf ]] || install -m 0644 health_check.conf.example /etc/health_check.conf
install -m 0644 cron/health_check.cron /etc/cron.d/health_check
install -m 0644 cron/logrotate.health_check /etc/logrotate.d/health_check
echo "Installed. Test now: /usr/local/bin/health_check.sh -c /etc/health_check.conf; echo exit=\$?"
