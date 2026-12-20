# Active Directory Homelab

A small Active Directory environment built in VMware Workstation: Windows Server 2025 domain controller, Windows 11 Enterprise client, department-based access control, Group Policy, and audit logging. Built to learn how Windows domains work from the administrator's side, as groundwork for security monitoring and pentesting practice.

**Stack:** Windows Server 2025 · Windows 11 Enterprise · AD DS · DNS · DHCP · Group Policy · SMB/NTFS · PowerShell · VMware Workstation

## Topology

```mermaid
graph TD

VMware["VMware Workstation"]

DC["DC01
Windows Server 2025

Roles:
• Active Directory
• DNS
• DHCP
• File Server
• Group Policy"]

CLIENT["LABUSER-1
Windows 11 Enterprise"]

VMware --> DC
VMware --> CLIENT

DC <-->|Domain Communication| CLIENT
```

The domain is `homelab.local`. The client gets its IP address and DNS server from the DC's DHCP scope, then authenticates against the DC and receives its Group Policy.

## OU and group structure

```mermaid
graph TD

TS["OU=TechSolutions"]

USERS["OU=Users"]

IT["OU=IT"]

HR["OU=HR"]

SALES["OU=Sales"]

FIN["OU=Finance"]

COMP["OU=Computers"]

SERV["OU=Servers"]

TS --> USERS

USERS --> IT
USERS --> HR
USERS --> SALES
USERS --> FIN

TS --> COMP
TS --> SERV
```

OUs are organized by department so Group Policy can target a department directly. Each department has a security group (`GG_IT`, `GG_HR`, `GG_Sales`, `GG_Finance`), and all folder access is granted to groups, never to individual users.

<p align="center">
  <img src="screenshots/01-aduc-ou-groups.png" alt="Active Directory Users and Computers showing the OU tree and groups" width="800"><br>
  <em>Active Directory Users and Computers: OU tree and security groups</em>
</p>

## What I built

- **Domain:** AD DS on Windows Server 2025 with integrated DNS (`homelab.local`).
- **DHCP:** scope handing out IP address, gateway and DNS server to domain clients.
- **Group Policy (4 GPOs):**

| GPO | Scope | What it does |
|---|---|---|
| Password Policy | Domain | Password and account lockout settings |
| Desktop Policy | Users | Company wallpaper |
| Drive Mapping | Users | Maps departmental drives via Group Policy Preferences, targeted by security group |
| Global Software | Computers | Assigns the Notepad++ MSI via Software Installation |

- **File shares:** one share per department plus `Software` (MSI repository) and `Wallpapers`. Share and NTFS permissions are both set per security group.
- **Provisioning:** [`scripts/New-BulkUsers.ps1`](scripts/New-BulkUsers.ps1) creates users from a CSV, places them in the right OU, and adds them to their department group. It is a simple script, but it handles the repetitive part of onboarding and skips users that already exist.

<p align="center">
  <img src="screenshots/02-gpmc-gpos.png" alt="Group Policy Management showing the GPOs and their links" width="800"><br>
  <em>Group Policy Management: GPOs and where they are linked</em>
</p>

<p align="center">
  <img src="screenshots/03-gpresult-client.png" alt="gpresult output on the client showing applied GPOs" width="800"><br>
  <em>gpresult on the client: policies applied to a domain user</em>
</p>

<p align="center">
  <img src="screenshots/04-client-desktop-drives.png" alt="Client desktop with company wallpaper and mapped network drive" width="800"><br>
  <em>Client desktop: wallpaper and department drive applied at logon</em>
</p>

## Security design decisions

- **Least privilege:** users reach only their own department's share. I tested this with a department account trying to open another department's folder.
- **Share + NTFS permissions:** the share permission is the outer gate and NTFS is the fine-grained one; the effective permission is the more restrictive of the two. Both are set per group.
- **Password policy:** complexity is enforced, with minimum length, password history and maximum age configured in a dedicated GPO (exact values in the screenshot below).
- **Account lockout:** accounts lock after repeated failed sign-ins, which slows password guessing against domain accounts. Tested in the monitoring section below.
- **Central software source:** the Notepad++ MSI is installed by GPO from a central `Software` share, so every domain computer gets the same package.
- **Initial passwords:** the provisioning script forces a password change at first logon. The example CSV contains placeholders only.

<p align="center">
  <img src="screenshots/06-access-denied.png" alt="Access denied when opening another department's share" width="700"><br>
  <em>Access denied: a user opening another department's share</em>
</p>

<p align="center">
  <img src="screenshots/05-share-ntfs-permissions.png" alt="Share and NTFS permissions on a department folder" width="700"><br>
  <em>Share and NTFS permissions granted only to the department group</em>
</p>

<p align="center">
  <img src="screenshots/07-password-lockout-policy.png" alt="Password and account lockout policy settings" width="700"><br>
  <em>Password and account lockout settings</em>
</p>

## Security monitoring

Audit policies configured on the domain controller (Advanced Audit Policy):

| Category | Events of interest |
|---|---|
| Logon / Logoff | 4624 (success), 4625 (failure) |
| Account Logon (Kerberos) | 4771 (pre-authentication failed, logged on the DC) |
| Account Lockout | 4740 |
| User Account Management | 4720 (account created) |
| Security Group Management | 4728 (member added to global group) |

Two tests I ran to confirm the logging works:

**1. Failed logons and lockout.** I entered a wrong password repeatedly for a test account until it locked out, then compared the two sides in Event Viewer: the client logged the 4625 failures, while DC01 logged the matching 4771 failures and the 4740 lockout.

<p align="center">
  <img src="screenshots/08-eventviewer-4625-4740.png" alt="Event Viewer showing 4625 failures and the 4740 lockout" width="800"><br>
  <em>Failed logons and the resulting lockout in Event Viewer</em>
</p>

**2. Provisioning trail.** Running the bulk-creation script generated 4720 (account created) and 4728 (group membership change) events, so automated changes are visible in the logs.

<p align="center">
  <img src="screenshots/09-eventviewer-4720-4728.png" alt="Event Viewer showing 4720 and 4728 events from the script run" width="800"><br>
  <em>Account creation and group membership events from the script run</em>
</p>

## Troubleshooting

| Problem | How I diagnosed it | Fix |
|---|---|---|
| MSI would not install through GPO | `gpresult /r /scope:computer` confirmed the GPO applied; `gpresult /h GPReport.html` showed the software installation failure; `Get-WinEvent` filtered on `MsiInstaller` / `Application Management` confirmed the install error | A cached older version of the package was on the client. Cleared it, then `gpupdate /force` and restarted |
| Drive mapping blocked by leftover shares | Deleted folders still had SMB shares attached (`Get-SmbShare`) | `Remove-SmbShare -Name <share> -Force`, then recreated the shares |
| GPOs still present after deleting in the GUI | `Get-GPO -All` still listed them | `Remove-GPO -Name <name>` |

<p align="center">
  <img src="screenshots/10-gpresult-report.png" alt="gpresult HTML report" width="800"><br>
  <em>gpresult HTML report used to confirm the software installation issue</em>
</p>

Commands used throughout: `gpresult`, `gpupdate /force`, `Get-WinEvent`, `Get-SmbShare`, `Get-GPO`, Event Viewer, GPMC.

## Next steps

- Sysmon on the DC and client for endpoint-level logging
- Windows Event Forwarding to centralize logs
- Wazuh or Splunk to collect and alert on the events above
- Kali Linux VM to attack my own domain (password spraying, Kerberoasting, BloodHound enumeration) and check what shows up in the logs
- Windows LAPS for local administrator passwords