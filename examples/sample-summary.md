# Microsoft 365 Copilot Oversharing Audit Summary

- **Generated:** 2026-12-07 00:00 UTC
- **Execution Mode:** SampleMode (Offline Synthetic Preview)
- **Stale ROT Threshold:** > 365 days inactive

## Executive Metrics

| Metric | Count |
| --- | ---: |
| Total Sites Audited | 6 |
| High-Risk Sites | 4 |
| Medium-Risk Sites | 1 |
| Low-Risk Sites | 1 |
| Anonymous Sharing Links (Anyone) | 9 |
| Org-Wide Sharing Links (EEEU / Org) | 34 |
| Stale ROT Sites (>365 days) | 3 |
| Sites Missing Sensitivity Labels | 4 |

## Site Risk Breakdown

| Site Name | Risk | Score | Anon Links | Org Links | Stale ROT | Sensitivity Label | Recommended Action |
| --- | --- | ---: | ---: | ---: | --- | --- | --- |
| Vendor Proposals & Tenders | **High** | 110 | 5 | 9 | Yes (410d) | None | Revoke anonymous links; Scope org-wide links to specific groups; Apply Purview sensitivity label; Archive or restrict from Copilot index (RCD); Review external sharing policy |
| Executive Board Pack 2023 | **High** | 110 | 1 | 4 | Yes (540d) | None | Revoke anonymous links; Scope org-wide links to specific groups; Apply Purview sensitivity label; Archive or restrict from Copilot index (RCD); Review external sharing policy |
| HR & Payroll Records | **High** | 95 | 3 | 12 | No | None | Revoke anonymous links; Scope org-wide links to specific groups; Apply Purview sensitivity label; Review external sharing policy |
| Legacy CRM Migration Staging | **High** | 55 | 0 | 2 | Yes (780d) | None | Scope org-wide links to specific groups; Apply Purview sensitivity label; Archive or restrict from Copilot index (RCD) |
| Finance & Tax Compliance | **Medium** | 25 | 0 | 7 | No | Confidential | Scope org-wide links to specific groups |
| Company Intranet Hub | **Low** | 0 | 0 | 0 | No | General | No immediate action required |

## Governance Alignment (ACSC Essential Eight & Privacy Act APP 11)

- **ACSC Essential Eight (Restrict Administrative & Access Privileges):** Eliminating `Anonymous` and broad `Everyone except external users` permissions enforces least-privilege access before Copilot indexes content.
- **Privacy Act 1988 — APP 11 (Security of Personal Information):** Auditing unlabelled HR, Payroll, and Board sites prevents accidental internal disclosure of sensitive PII via Copilot prompts.
- **Recommended Next Steps:** Apply SharePoint Restricted Content Discovery (RCD) to high-risk or stale ROT sites, revoke anonymous links, and enforce Microsoft Purview sensitivity labels before enabling Copilot licenses.
