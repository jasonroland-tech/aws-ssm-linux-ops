# Fleet Operations (Linux and Windows) with AWS Systems Manager

> **Loom walkthrough:** _link coming soon_

Lakeview's mixed fleet (three Amazon Linux servers and a Windows Server running IIS), run the way a modern ops team runs them: private subnets with VPC endpoints, no SSH or RDP, no public IPs, every admin session recorded, security patches on a schedule one server at a time, and an Ansible baseline that State Manager reapplies every 30 minutes so manual changes drift back.

## What this proves

| Skill | Evidence |
| --- | --- |
| Secure access | Private subnet, no public IPs, Systems Manager over VPC endpoints, zero inbound rules, IMDSv2 required ([`network.tf`](infra/network.tf), [`servers.tf`](infra/servers.tf)) |
| Windows Server | IIS enforced by a PowerShell State Manager baseline, RDP disabled, Windows patch baseline, port forwarding to view IIS |
| Audit | Session transcripts to CloudWatch, StartSession events in CloudTrail ([`sessions.tf`](infra/sessions.tf)) |
| Patch management | Baseline with 7 day approval, daily scans, weekly maintenance window, rolling with error threshold ([`patching.tf`](infra/patching.tf)) |
| Configuration management | Ansible baseline applied by State Manager on a schedule ([`site.yml`](ansible/site.yml), [`config.tf`](infra/config.tf)) |
| Linux admin | systemd services, auditd, chrony, sysctl hardening, login banners |
| Terraform | Latest AMI via SSM parameter, encrypted volumes, S3 remote state |

## Results

| Test | Expected | Result |
| --- | --- | --- |
| Managed fleet | 4 nodes online in Fleet Manager | _pending_ |
| No way in | Session works; servers have no public IP; traffic over VPC endpoints | _pending_ |
| Windows | PowerShell session, IIS through a tunnel, stopped IIS restored by State Manager | _pending_ |
| Session audit | Commands in CloudWatch, StartSession in CloudTrail | _pending_ |
| Patching | Scan shows compliance; rolling install one at a time | _pending_ |
| Drift correction | sshd started by hand is stopped again; banner restored | _pending_ |

## Engineering standards

- **Every push:** format and validate checks, tests, and a Trivy scan for misconfigurations and committed secrets, published to the repo's Security tab.
- **Dependabot** opens weekly pull requests to keep GitHub Actions, Terraform providers, packages and base images current.
- **Changes go through pull requests** with a template (what and why, testing, risk and rollback, security impact) and a CODEOWNERS review.

## Run it

See [LAB-GUIDE.md](LAB-GUIDE.md).
