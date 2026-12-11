#!/usr/bin/env bash
# Removes everything install.sh added. Run with: sudo ./uninstall.sh
set -euo pipefail
if [[ $EUID -ne 0 ]]; then echo "Run as root: sudo ./uninstall.sh" >&2; exit 1; fi
rm -f /usr/local/bin/health_check.sh /etc/cron.d/health_check /etc/logrotate.d/health_check
echo "Removed. Config /etc/health_check.conf and log /var/log/health_check.log were kept; delete them by hand if you want."
