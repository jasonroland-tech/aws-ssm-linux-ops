# Linux Fleet Operations with AWS Systems Manager

> **Loom walkthrough:** _link coming soon_

Three Amazon Linux servers for Lakeview's reporting app, run the way a modern ops team runs them: no SSH keys and no open ports, every admin session recorded, security patches on a schedule one server at a time, and an Ansible baseline that State Manager reapplies every 30 minutes so manual changes drift back.

## What this proves

| Skill | Evidence |
| --- | --- |
| Secure access | Session Manager only; security group with zero inbound rules; IMDSv2 required ([`servers.tf`](infra/servers.tf)) |
| Audit | Session transcripts to CloudWatch, StartSession events in CloudTrail ([`sessions.tf`](infra/sessions.tf)) |
| Patch management | Baseline with 7 day approval, daily scans, weekly maintenance window, rolling with error threshold ([`patching.tf`](infra/patching.tf)) |
| Configuration management | Ansible baseline applied by State Manager on a schedule ([`site.yml`](ansible/site.yml), [`config.tf`](infra/config.tf)) |
| Linux admin | systemd services, auditd, chrony, sysctl hardening, login banners |
| Terraform | Latest AMI via SSM parameter, encrypted volumes, S3 remote state |

## Results

| Test | Expected | Result |
| --- | --- | --- |
| Managed fleet | 3 nodes online in Fleet Manager | _pending_ |
| No SSH | Session works; port 22 times out | _pending_ |
| Session audit | Commands in CloudWatch, StartSession in CloudTrail | _pending_ |
| Patching | Scan shows compliance; rolling install one at a time | _pending_ |
| Drift correction | sshd started by hand is stopped again; banner restored | _pending_ |

## Run it

See [LAB-GUIDE.md](LAB-GUIDE.md).
