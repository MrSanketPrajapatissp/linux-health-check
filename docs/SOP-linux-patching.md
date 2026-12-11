# SOP: Patching a Linux Server

| | |
|---|---|
| Purpose | Apply OS security and bug-fix updates without unplanned downtime |
| Scope | Ubuntu/Debian (apt) and RHEL/Amazon Linux (dnf/yum) servers |
| Owner | Ops on-call engineer |
| Frequency | Monthly; critical CVEs within 72 hours |
| Change ticket | Required for production |

## 1. Before the window
1. Raise the change ticket: server list, window, rollback plan, approver.
2. Notify app owners and users of the window.
3. Patch **non-production first**; production only after 24-48 h with no issues.
4. Take a backup: VM/EBS snapshot or AMI (`aws ec2 create-image --no-reboot ...`). Record the snapshot ID in the ticket.
5. Record the baseline:
   ```bash
   uname -r; uptime; df -h; systemctl --failed
   sudo health_check.sh -c /etc/health_check.conf; echo "exit code: $?"
   ```
6. If the server sits behind a load balancer, drain it first.

## 2. Apply updates
**Ubuntu/Debian**
```bash
sudo apt update
apt list --upgradable                # review; note kernel and critical packages
sudo apt upgrade -y                  # or: sudo unattended-upgrade for security-only
```
**RHEL / Amazon Linux**
```bash
sudo dnf check-update
sudo dnf updateinfo list security    # security advisories only
sudo dnf upgrade --security -y       # or: sudo dnf upgrade -y
```
Hold a package that must not change: `sudo apt-mark hold <pkg>` / `dnf versionlock add <pkg>`.

## 3. Reboot if needed
```bash
[ -f /var/run/reboot-required ] && echo "reboot needed"     # Debian/Ubuntu
sudo needs-restarting -r                                     # RHEL
sudo reboot
```
Reboot one node at a time in a cluster.

## 4. Verify
1. Server back on SSH/Session Manager within 10 minutes.
2. `uname -r` shows the new kernel; `systemctl --failed` is empty.
3. `health_check.sh` exits 0; application URL returns 200.
4. Put the node back in the load balancer; watch error rate and CPU for 15 minutes.

## 5. Rollback
- Package problem: `sudo apt install <pkg>=<old-version>` / `sudo dnf history undo <id>`.
- Kernel problem: pick the previous kernel in the GRUB menu, then set it as default.
- Server broken: restore from the snapshot/AMI taken in step 1.4.

## 6. Close
Update the ticket with packages changed (`/var/log/apt/history.log` or `dnf history info`), reboot time, verification results, and any issue found. Close the change.
