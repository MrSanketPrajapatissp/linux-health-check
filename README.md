# linux-health-check

A Bash script that checks a Linux server's health every 5 minutes using cron, plus a written SOP for patching Linux servers.

![ci](https://github.com/MrSanketPrajapatissp/linux-health-check/actions/workflows/ci.yml/badge.svg)

## What it checks

| Check | How | Fails when (default) |
|---|---|---|
| Disk | `df` on every real filesystem | 80% full or more |
| Memory | `/proc/meminfo`: (MemTotal - MemAvailable) / MemTotal | 90% used or more |
| CPU load | 1-minute load average vs number of cores | load > cores |
| Services | `systemctl is-active` (also accepts socket-activated units) | a listed service is not running |
| Pending reboot | `/var/run/reboot-required` or `needs-restarting -r` | WARN only, never fails |

Each result is written to `/var/log/health_check.log` and to syslog (`journalctl -t health_check`).
**Exit code:** `0` = all OK, `1` = something failed, `2` = wrong usage. Monitoring tools, cron or CI can act on it.

Tested on Ubuntu 22.04 (help, bad input, normal run, forced disk failure, reboot warning, non-root run, install, logrotate, uninstall). CI runs ShellCheck and the script on Ubuntu 24.04 with systemd on every push. Written for RHEL-family too (crond, dnf, needs-restarting); not yet tested there.

---

## Beginner guide: run it step by step

### Step 1. Get a Linux machine (pick one)
| Option | How | Cost |
|---|---|---|
| **A. WSL on Windows (fastest)** | PowerShell as admin: `wsl --install -d Ubuntu-24.04`, reboot, open "Ubuntu" from Start, create a user | Free |
| B. VirtualBox VM | Download Ubuntu Server 24.04 ISO from ubuntu.com, new VM 2 GB RAM / 20 GB disk, install with "OpenSSH server" ticked | Free |
| C. AWS EC2 | t2.micro / t3.micro, Ubuntu 24.04 AMI, connect with Session Manager or SSH | Free tier; **terminate it when done** |

On WSL, systemd must be on (it is by default on new installs). Check: `systemctl is-system-running` should print `running` or `degraded`. If it says "System has not been booted with systemd", run `echo -e "[boot]\nsystemd=true" | sudo tee /etc/wsl.conf`, then in PowerShell `wsl --shutdown` and reopen Ubuntu.

### Step 2. Install git and cron, download the project
```bash
# Ubuntu / Debian
sudo apt update && sudo apt install -y git cron
# Rocky / RHEL / Amazon Linux instead:
# sudo dnf install -y git cronie && sudo systemctl enable --now crond

git clone https://github.com/MrSanketPrajapatissp/linux-health-check.git
cd linux-health-check
```

### Step 3. Run it once by hand (no install needed)
```bash
./health_check.sh -h                        # help text
sudo ./health_check.sh; echo "exit code: $?"
```
**Expected** (numbers will differ):
```
2026-12-11 10:05:01 web01 OK   disk / 41%
2026-12-11 10:05:01 web01 OK   memory 37%
2026-12-11 10:05:01 web01 OK   load 0.12 (2 cores)
2026-12-11 10:05:01 web01 OK   service ssh active
2026-12-11 10:05:01 web01 OK   service cron active
exit code: 0
```

### Step 4. Install it with the cron schedule
```bash
sudo ./install.sh
```
This copies:
| File | Goes to | Purpose |
|---|---|---|
| `health_check.sh` | `/usr/local/bin/health_check.sh` | the script |
| `health_check.conf.example` | `/etc/health_check.conf` | thresholds and services (not overwritten if it exists) |
| `cron/health_check.cron` | `/etc/cron.d/health_check` | run every 5 minutes as root |
| `cron/logrotate.health_check` | `/etc/logrotate.d/health_check` | rotate the log weekly, keep 4 |

### Step 5. Configure (optional)
```bash
sudo nano /etc/health_check.conf      # change DISK_WARN, MEM_WARN, SERVICES
```
Example for a web server: `SERVICES="ssh cron nginx"`. Save: `Ctrl+O`, Enter, `Ctrl+X`.

### Step 6. Confirm cron runs it
Wait 5 minutes, then:
```bash
sudo tail -n 20 /var/log/health_check.log     # new lines every 5 minutes
journalctl -t health_check --since "10 min ago"
grep health_check /var/log/syslog | tail -3   # Ubuntu: cron's own record of running it
```
Cron line explained (`/etc/cron.d/health_check`):
```
*/5  *  *  *  *  root  /usr/local/bin/health_check.sh -c /etc/health_check.conf >/dev/null 2>&1
min hour day month weekday  user  command      (*/5 = every 5 minutes)
```

### Step 7. Prove it catches problems
```bash
# Stop a service -> FAIL, exit code 1
sudo systemctl stop cron
sudo health_check.sh -c /etc/health_check.conf; echo "exit code: $?"
sudo systemctl start cron

# Lower the disk threshold to force a disk FAIL (safer than filling the disk)
sudo DISK_WARN=1 health_check.sh; echo "exit code: $?"
```

### Step 8. Remove it
```bash
sudo ./uninstall.sh
```

---

## Files
| File | What it is |
|---|---|
| `health_check.sh` | the check script |
| `health_check.conf.example` | settings template |
| `install.sh` / `uninstall.sh` | install or remove everything |
| `cron/` | cron schedule and log rotation |
| `docs/SOP-linux-patching.md` | how to patch a Linux server safely |
| `.github/workflows/ci.yml` | on every push: ShellCheck lint, run the script, test install/uninstall |

## Design choices (interview talking points)
- **MemAvailable, not MemFree:** Linux uses spare RAM as file cache; "free" looks low on a healthy server.
- **Exit codes:** lets any scheduler or monitoring agent alert on non-zero without parsing text.
- **`/etc/cron.d` file, not `crontab -e`:** a file is versioned, reviewable and installed by a script; no hidden per-user crontab.
- **Socket-activated services:** Ubuntu 24.04 starts SSH on demand (`ssh.socket`), so `ssh.service` can be inactive while SSH works. The script accepts either.
- **Log rotation:** without it a log written every 5 minutes grows forever.
- **Not a monitoring system:** for a real fleet use CloudWatch agent / Prometheus node_exporter. This shows the fundamentals they automate.

## Next improvements
- Send FAIL lines to email, Slack or an SNS topic
- Push results as a CloudWatch custom metric
- Check certificate expiry and NTP time sync
