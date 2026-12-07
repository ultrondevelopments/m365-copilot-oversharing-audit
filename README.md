# M365 Copilot Oversharing Audit Toolkit (Read-Only)

A production-grade, **strictly read-only** PowerShell 7+ and Microsoft Graph audit toolkit for IT administrators, security engineers, and Microsoft 365 architects preparing for **Microsoft 365 Copilot** deployment.

Detects SharePoint Online and Microsoft Teams oversharing risks—**anonymous sharing links**, **organization-wide ("Everyone except external users") links**, **stale ROT (Redundant, Obsolete, Trivial) sites**, **external sharing exposure**, and **missing Purview sensitivity labels**—aligned with the Australian **ACSC Essential Eight** and **Privacy Act 1988 (APP 11)** governance.

---

## Why Audit Before Enabling Microsoft 365 Copilot?

Microsoft 365 Copilot does not bypass permissions—it **accelerates discovery of every permission you already have**.

In most M365 tenants, years of organic collaboration leave behind:
- **"Anyone with the link"** (`anonymous`) URLs on HR, Payroll, Finance, or Tender folders
- **"Everyone except external users"** (`organization`) links that expose departmental Teams files to the entire company
- **Stale ROT sites** (abandoned project sites, legacy migrations, old board packs) with outdated ACLs
- **Unlabelled SharePoint sites** missing Microsoft Purview sensitivity labels or Restricted Content Discovery (RCD) controls

Before Copilot indexes your semantic graph, a single natural-language prompt can surface overshared files across teams. This toolkit gives you a fast, zero-risk, read-only inventory before you assign Copilot licenses.

---

## Architecture & Least-Privilege Security

This toolkit is designed for **zero-trust, read-only execution**:

- **Zero write/modify/delete calls:** Only `GET` requests via `Invoke-MgGraphRequest` and `Connect-MgGraph`. No site settings, permissions, or files are ever altered.
- **Least-privilege Microsoft Graph scopes:**
  - `Sites.Read.All` — Enumerate SharePoint sites, drives, top-level items, sensitivity labels, and sharing permissions.
  - `Reports.Read.All` — Retrieve the 30-day SharePoint site usage report (`getSharePointSiteUsageDetail(period='D30')`) for activity dates, file counts, and storage metrics.
  - `Directory.Read.All` — Resolve site/group ownership metadata.
- **Deterministic Risk Scoring:** Each site is scored (`High`, `Medium`, `Low`) based on:
  - Anonymous links (`+40` points, automatic `High` risk)
  - Org-wide / EEEU links (`+25` points)
  - External sharing enabled (`+15` points)
  - Missing Purview sensitivity label (`+15` points)
  - Stale ROT site inactive beyond `-StaleDays` (`+15` points)

---

## Quickstart

### Prerequisites

- **PowerShell 7.0+** (`pwsh`)
- **Microsoft.Graph PowerShell SDK**:
  ```powershell
  Install-Module Microsoft.Graph -Scope CurrentUser
  ```

### 1. Preview Output Offline (`-SampleMode`)

Generate realistic sample reports (`copilot-oversharing-report.csv` and `copilot-oversharing-summary.md`) without connecting to a tenant:

```powershell
./scripts/Invoke-CopilotOversharingAudit.ps1 -SampleMode -OutputPath ./output
```

Or validate and preview the bundled sample output on Linux/macOS/Windows using Python 3:

```bash
python3 scripts/Test-SampleReport.py
```

### 2. Validate Planned Read-Only Queries (`-DryRun`)

Inspect the exact Graph scopes and `GET` endpoints before authenticating:

```powershell
./scripts/Invoke-CopilotOversharingAudit.ps1 -DryRun -StaleDays 180 -MaxSites 50
```

### 3. Run Against a Live Microsoft 365 Tenant

```powershell
./scripts/Invoke-CopilotOversharingAudit.ps1 -OutputPath ./audit-results -StaleDays 365
```

#### Parameters

| Parameter | Default | Description |
| --- | --- | --- |
| `-OutputPath` | `./output` | Directory for `copilot-oversharing-report.csv` and `copilot-oversharing-summary.md` |
| `-StaleDays` | `365` | Days of inactivity before a site is flagged as a stale ROT site |
| `-MaxSites` | `0` | Limit number of sites audited (`0` = all sites; useful for large-tenant pilots) |
| `-DryRun` | `$false` | Print planned read-only Graph scopes and endpoints without connecting or writing files |
| `-SampleMode` | `$false` | Run offline using synthetic Australian enterprise sample data |
| `-IncludePersonalSites` | `$false` | Include OneDrive for Business personal sites (`-my.sharepoint.com`) |

---

## Sample Output

See [`examples/sample-summary.md`](examples/sample-summary.md) and [`examples/sample-report.csv`](examples/sample-report.csv) for full examples.

```markdown
| Site Name | Risk | Score | Anon Links | Org Links | Stale ROT | Sensitivity Label | Recommended Action |
| --- | --- | ---: | ---: | ---: | --- | --- | --- |
| Vendor Proposals & Tenders | High | 110 | 5 | 9 | Yes (410d) | None | Revoke anonymous links; Scope org-wide links to specific groups; Apply Purview sensitivity label; Archive or restrict from Copilot index (RCD); Review external sharing policy |
| HR & Payroll Records | High | 95 | 3 | 12 | No | None | Revoke anonymous links; Scope org-wide links to specific groups; Apply Purview sensitivity label; Review external sharing policy |
| Finance & Tax Compliance | Medium | 25 | 0 | 7 | No | Confidential | Scope org-wide links to specific groups |
| Company Intranet Hub | Low | 0 | 0 | 0 | No | General | No immediate action required |
```

---

## Australian Compliance Alignment (ACSC Essential Eight & Privacy Act APP 11)

| Framework / Control | How This Audit Helps |
| --- | --- |
| **ACSC Essential Eight — Restrict Administrative & Access Privileges** | Identifies over-permissioned SharePoint/Teams containers (`Anonymous` and `Everyone except external users` links) so least-privilege access is enforced before Copilot indexing. |
| **Privacy Act 1988 — Australian Privacy Principle 11 (APP 11)** | Helps organisations take reasonable steps to protect personal information (HR, Payroll, Customer PII) from unauthorised internal access or accidental Copilot disclosure. |
| **Microsoft Purview & SharePoint RCD** | Pinpoints unlabelled and stale ROT sites ready for **Restricted Content Discovery (RCD)**, sensitivity labelling, or archival. |

---

## Need Help Remediating or Assessing Copilot Readiness?

- **Quick Browser Check:** Try our free 60-second [Copilot Security Readiness Assessment (Australia)](https://ultrondevelopments.com.au/copilot-security-readiness-assessment-australia)
- **M365 Security & Governance:** [Microsoft 365 Security & Copilot Governance Consulting](https://ultrondevelopments.com.au/microsoft-365-security-consulting)
- **Copilot Rollout & Architecture:** [Microsoft Copilot Consulting Australia](https://ultrondevelopments.com.au/microsoft-copilot-consulting)
- **Built by:** [Ultron Software Engineering](https://ultron.com.au/)

---

## License

MIT License — Copyright (c) 2026 Ultron Developments Pty. Ltd. See [LICENSE](LICENSE).
