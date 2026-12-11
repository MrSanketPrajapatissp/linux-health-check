# linux-health-check

A small bash health check for a Linux server, run by cron every 5 minutes, plus a written patching SOP.

## What it checks
| Check | Rule | Default |
|---|---|---|
| Disk | % used on each real filesystem | FAIL at 80% |
| Memory | (MemTotal - MemAvailable) / MemTotal | FAIL at 90% |
| Load | 1-min load average vs CPU cores | FAIL if load > cores |
| Services | `systemctl is-active` for each unit | `sshd cron` |
| Reboot | `/var/run/reboot-required` present | WARN only |

Each line goes to `/var/log/health_check.log`. Exit code is `0` when all checks pass and `1` when any fails, so cron, a monitoring agent or a CI job can act on it.

## Install (Ubuntu/Debian or RHEL-family, as root)
```bash
git clone https://github.com/<you>/linux-health-check.git && cd linux-health-check
sudo ./install.sh
sudo nano /etc/health_check.conf        # set SERVICES, thresholds
sudo /usr/local/bin/health_check.sh -c /etc/health_check.conf; echo "exit=$?"
```
On RHEL the cron service is `crond`; set `SERVICES="sshd crond"`.

## Test a failure
```bash
fallocate -l 2G /tmp/fill && sudo health_check.sh -c /etc/health_check.conf; rm /tmp/fill
sudo systemctl stop cron && sudo health_check.sh -c /etc/health_check.conf; sudo systemctl start cron
```

## Sample output
```
2026-12-11 10:05:01 web01 OK   disk / 41%
2026-12-11 10:05:01 web01 OK   memory 37%
2026-12-11 10:05:01 web01 OK   load 0.12 (2 cores)
2026-12-11 10:05:01 web01 OK   service sshd active
2026-12-11 10:05:01 web01 FAIL service nginx NOT active
```

## Files
- `health_check.sh` - the check
- `health_check.conf.example` - thresholds and service list
- `cron/health_check.cron` - `/etc/cron.d` entry, every 5 minutes
- `cron/logrotate.health_check` - weekly rotation, 4 kept
- `install.sh` - installs all of the above
- `docs/SOP-linux-patching.md` - how to patch a Linux server safely

## Next steps
- Send FAIL lines to email/Slack or push a CloudWatch custom metric
- Run `shellcheck health_check.sh` in GitHub Actions
