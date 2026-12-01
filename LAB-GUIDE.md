# Lab guide: fleet operations with Systems Manager (Linux and Windows, no SSH or RDP)

**Scenario:** Lakeview's reporting app runs on three Linux servers and a Windows Server running IIS. Admins SSH in with a shared key, patching happens "when someone remembers," and every server is configured a little differently. You replace all of that: no SSH key and no open port, every session recorded, security patches on a schedule one server at a time, and a configuration baseline that puts back anything changed by hand.

**Four parts, 40 minutes each. Cost:** about $0.15 an hour (three Linux servers, one Windows Server, a NAT gateway, and private VPC endpoints). Destroy at the end of each session.

📸 = screenshot for the README. Redact account IDs and instance IDs if you like.

## Before you start

- [ ] [aws-landing-zone](https://github.com/jasonroland-tech/aws-landing-zone) done; state bucket from [aws-app-platform](https://github.com/jasonroland-tech/aws-app-platform) Part 1 exists.
- [ ] `aws sso login --profile lakeview-dev && export AWS_PROFILE=lakeview-dev`
- [ ] **Session Manager plugin** for the AWS CLI: `brew install --cask session-manager-plugin`, then check `session-manager-plugin --version`.
- [ ] **Don't** open Session Manager > Preferences in the console before Part 1; Terraform creates that settings document. (If it already exists, run `terraform import aws_ssm_document.session_prefs SSM-SessionManagerRunShell` before applying.)

## Part 1: Servers with no way in (40 min)

**1. Build the fleet.**
```bash
cd infra
terraform init -backend-config="bucket=lakeview-tfstate-$(aws sts get-caller-identity --query Account --output text)"
terraform apply
```
**2. Check they're managed.** Systems Manager > **Fleet Manager**: four nodes (three Linux, one Windows), status Online (give them 2 to 3 minutes). 📸

**3. Connect without SSH.**
```bash
eval "$(terraform output -raw start_session)"
whoami; cat /etc/os-release | head -2; exit
```
You're on the server. There's no key file, and the security group has **zero inbound rules**. 📸 the security group's empty Inbound tab.

**4. Prove there's no way in.** EC2 console: the servers have **no public IP at all**. They sit in a private subnet, and Session Manager traffic never touches the internet: it goes through **VPC endpoints** (VPC > Endpoints: `ssm`, `ssmmessages`, `ec2messages`, `logs`, plus an S3 gateway endpoint). 📸 the endpoints list.
*Why this is the production pattern:* even if a security group were misconfigured, there's no internet path to these servers.

**5. Find the recording.** CloudWatch > Log groups > `/lakeview/ssm-sessions`: every command you typed. CloudTrail > Event history > **StartSession** shows who connected, from where, to which server. 📸 both.
*Why it matters:* with SSH, a shared key means you can't tell who did what. Here every session ties back to a person's Okta identity.

## Part 2: Patching on a schedule (40 min)

**6. See what's missing.** State Manager > association `lakeview-daily-patch-scan` > **Apply association now**. After a few minutes, Patch Manager > **Compliance reporting** shows each server compliant or missing patches. 📸
*How the pieces fit:* the **baseline** decides which patches are approved (security, critical and important, 7 days after release). The **patch group** tag connects servers to that baseline. The daily **scan** reports and never changes anything.

**7. Read the maintenance window.** Maintenance Windows > `lakeview-weekly-patching`: Sundays 3 AM Central, max concurrency **1**, max errors **1**.
*Why:* one server at a time means the app keeps running while each one reboots, and the first failure stops the rollout before it hits the whole fleet.

**8. Patch now, the safe way.** Run Command > Run command > `AWS-RunPatchBaseline` > Operation **Install**, Reboot option **RebootIfNeeded** > Targets: specify instance tags `PatchGroup = lakeview-linux` > Rate control: concurrency **1**, error threshold **1** > Output: write to CloudWatch if you like > Run.
Watch the servers go one by one. Rerun the scan: all compliant. 📸 the compliance page after.

## Part 3: Configuration that fixes itself (40 min)

**9. Read the baseline.** [`ansible/site.yml`](ansible/site.yml) makes sure that:
- time sync and audit logging run,
- **SSH is off**,
- a login banner is set,
- kernel network hardening is in place,
- an ops group exists.

Terraform uploaded it to S3. State Manager association `lakeview-linux-baseline` runs it every 30 minutes on every server tagged `Role = reporting`.

**10. Apply it now.** State Manager > `lakeview-linux-baseline` > **Apply association now**. Execution history > a server > output shows the Ansible play recap. 📸 the recap (`changed=` on the first run).

**11. Cause drift.** Start a session on server 1 and break two things:
```bash
sudo systemctl start sshd
echo "temporary change" | sudo tee /etc/issue
exit
```
**12. Watch it come back.** Apply the association again (or wait for the 30 minute run). Start a session: `systemctl is-active sshd` says **inactive**, and `/etc/issue` has the banner again. 📸
*Why it matters:* this is configuration management. The servers converge to the approved state on their own; a quick manual fix during an incident can't quietly become permanent.

**13. Run one command across the fleet.** Run Command > `AWS-RunShellScript` > command `cat /etc/lakeview-baseline; uptime` > target tag `Role = reporting` > Run. One command, three results, all logged.

## Part 4: Windows Server and IIS, the same way (40 min)

Most companies run a mixed fleet. The Windows server (`lakeview-web-win-1`) gets the same treatment: no RDP, no public IP, patched on schedule, configuration enforced.

**14. PowerShell without RDP.**
```bash
aws ssm start-session --target $(terraform -chdir=infra output -raw windows_instance_id)
```
You land in a **PowerShell** prompt on a private Windows server. Try `Get-Service W3SVC`, `Get-WindowsFeature Web-Server`, `Get-HotFix | Sort-Object InstalledOn -Desc | Select -First 5`. Type `exit` to leave. 📸
**15. See the IIS site through a tunnel.**
```bash
eval "$(terraform -chdir=infra output -raw view_iis_locally)"
```
Open http://localhost:8081: the Lakeview Reporting page, served by IIS on a server with no public IP and no open inbound port. 📸
*How:* Session Manager port forwarding, the same way admins reach internal web consoles without a VPN.

**16. Windows desired state.** State Manager runs [`Lakeview-ApplyWindowsBaseline`](infra/config.tf) every 30 minutes: IIS installed and running, health page in place, firewall on, **RDP disabled**. Break it from your PowerShell session:
```powershell
Stop-Service W3SVC; Set-Service W3SVC -StartupType Disabled
```
Apply the association (`lakeview-windows-baseline` > Apply association now) and IIS is back and set to Automatic. 📸 the execution output.

**17. Windows patching.** Patch Manager > Compliance: the Windows server reports against `lakeview-windows-2022` (critical and security updates, 7 day delay). The same Sunday maintenance window patches Linux first, then Windows, one server at a time. Run `AWS-RunPatchBaseline` with **Install** on the Windows server now and watch it reboot and come back compliant. 📸

**18. Clean up.** `terraform destroy`, then commit and push.

## Interview talking points

- **"How do you give admins server access?"** Session Manager through their SSO identity. No keys, no bastion, no open ports, sessions recorded.
- **"How do you patch?"** Baseline with an approval delay, daily compliance scans, a weekly maintenance window, rolling one at a time with an error threshold.
- **"Ansible or Systems Manager?"** Both. Ansible defines the desired state; State Manager applies it on a schedule with no inbound SSH (which a classic Ansible push would need).
- **"Do you have Windows experience on AWS?"** PowerShell through Session Manager, IIS enforced by State Manager, a Windows patch baseline in the same maintenance window, RDP disabled.
- **Production changes still to make:** session logs encrypted with KMS, patch compliance reported into Security Hub, and an Active Directory join for Windows if the company uses it.
