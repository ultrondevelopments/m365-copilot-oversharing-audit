#Requires -Version 7.0
<#
.SYNOPSIS
    Read-only Microsoft 365 Copilot oversharing & data-readiness audit toolkit.

.DESCRIPTION
    Audits SharePoint Online and Microsoft Teams-backed SharePoint sites before
    enabling Microsoft 365 Copilot. Identifies:
      - Anonymous sharing links ("Anyone with the link")
      - Organization-wide sharing links ("Everyone except external users" / org-wide)
      - Stale ROT (Redundant, Obsolete, Trivial) sites exceeding -StaleDays
      - Sites with external sharing enabled
      - Sites missing Microsoft Purview sensitivity labels

    Strictly READ-ONLY: uses only least-privilege Microsoft Graph read scopes
    (Sites.Read.All, Reports.Read.All, Directory.Read.All) and executes zero
    write, modify, or delete operations.

    Aligned with Australian ACSC Essential Eight and Privacy Act 1988 (APP 11)
    data-protection governance.

.PARAMETER OutputPath
    Directory where copilot-oversharing-report.csv and
    copilot-oversharing-summary.md will be written. Defaults to "./output".

.PARAMETER StaleDays
    Number of days without site activity after which a site is flagged as
    stale (ROT). Defaults to 365.

.PARAMETER MaxSites
    Maximum number of SharePoint sites to audit (0 = unlimited). Useful for
    pilot runs in large tenants. Defaults to 0.

.PARAMETER DryRun
    Validates parameters and displays the planned read-only Graph scopes and
    endpoints without connecting to Microsoft Graph or writing output files.

.PARAMETER SampleMode
    Runs offline using a built-in synthetic dataset so architects can preview
    the CSV and Markdown reports without connecting to a live M365 tenant.

.PARAMETER IncludePersonalSites
    Include OneDrive for Business personal sites (-my.sharepoint.com). By
    default, only team, communication, and hub SharePoint sites are audited.

.EXAMPLE
    ./scripts/Invoke-CopilotOversharingAudit.ps1 -SampleMode -OutputPath ./preview

.EXAMPLE
    ./scripts/Invoke-CopilotOversharingAudit.ps1 -DryRun -StaleDays 180 -MaxSites 50

.EXAMPLE
    ./scripts/Invoke-CopilotOversharingAudit.ps1 -OutputPath ./audit-results -StaleDays 365

.NOTES
    Copyright (c) 2026 Ultron Developments Pty. Ltd. (MIT License)
    https://github.com/ultrondevelopments/m365-copilot-oversharing-audit
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [ValidateNotNullOrEmpty()]
    [string]$OutputPath = "./output",

    [Parameter(Mandatory = $false)]
    [ValidateRange(1, 3650)]
    [int]$StaleDays = 365,

    [Parameter(Mandatory = $false)]
    [ValidateRange(0, 100000)]
    [int]$MaxSites = 0,

    [Parameter(Mandatory = $false)]
    [switch]$DryRun,

    [Parameter(Mandatory = $false)]
    [switch]$SampleMode,

    [Parameter(Mandatory = $false)]
    [switch]$IncludePersonalSites
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

# Least-privilege, strictly read-only Microsoft Graph scopes
$RequiredScopes = @(
    "Sites.Read.All"
    "Reports.Read.All"
    "Directory.Read.All"
)

function Write-Banner {
    Write-Host ""
    Write-Host "=================================================================" -ForegroundColor Cyan
    Write-Host "  M365 Copilot Oversharing Audit Toolkit (Read-Only)" -ForegroundColor Cyan
    Write-Host "  ACSC Essential Eight & Privacy Act APP 11 Alignment" -ForegroundColor DarkCyan
    Write-Host "=================================================================" -ForegroundColor Cyan
    Write-Host ""
}

function Get-SiteRiskAssessment {
    param(
        [int]$AnonymousLinks,
        [int]$OrgWideLinks,
        [bool]$IsStale,
        [bool]$ExternalSharingEnabled,
        [bool]$HasSensitivityLabel
    )

    $score = 0
    $factors = [System.Collections.Generic.List[string]]::new()

    if ($AnonymousLinks -gt 0) {
        $score += 40
        $factors.Add("Anonymous links ($AnonymousLinks)")
    }
    if ($OrgWideLinks -gt 0) {
        $score += 25
        $factors.Add("Org-wide links ($OrgWideLinks)")
    }
    if ($ExternalSharingEnabled) {
        $score += 15
        $factors.Add("External sharing enabled")
    }
    if (-not $HasSensitivityLabel) {
        $score += 15
        $factors.Add("Missing sensitivity label")
    }
    if ($IsStale) {
        $score += 15
        $factors.Add("Stale ROT site (>$StaleDays days)")
    }

    if ($AnonymousLinks -gt 0 -or $score -ge 50) {
        $riskLevel = "High"
    }
    elseif ($score -ge 25) {
        $riskLevel = "Medium"
    }
    else {
        $riskLevel = "Low"
    }

    $actions = [System.Collections.Generic.List[string]]::new()
    if ($AnonymousLinks -gt 0) { $actions.Add("Revoke anonymous links") }
    if ($OrgWideLinks -gt 0) { $actions.Add("Scope org-wide links to specific groups") }
    if (-not $HasSensitivityLabel) { $actions.Add("Apply Purview sensitivity label") }
    if ($IsStale) { $actions.Add("Archive or restrict from Copilot index (RCD)") }
    if ($ExternalSharingEnabled -and $riskLevel -eq "High") { $actions.Add("Review external sharing policy") }
    if ($actions.Count -eq 0) { $actions.Add("No immediate action required") }

    return [PSCustomObject]@{
        RiskLevel         = $riskLevel
        RiskScore         = $score
        RiskFactors       = if ($factors.Count -gt 0) { $factors -join "; " } else { "None" }
        RecommendedAction = $actions -join "; "
    }
}

function Get-SampleAuditData {
    param(
        [int]$StaleThresholdDays
    )

    $today = (Get-Date).Date
    $rawSamples = @(
        [PSCustomObject]@{
            SiteName               = "HR & Payroll Records"
            SiteUrl                = "https://contosoau.sharepoint.com/sites/hr-payroll"
            SiteTemplate           = "TEAMCHANNEL#1"
            LastActivityDate       = $today.AddDays(-14).ToString("yyyy-MM-dd")
            FileCount              = 4820
            StorageUsedMB          = 12450.5
            ExternalSharingEnabled = $true
            SensitivityLabel       = ""
            AnonymousLinks         = 3
            OrgWideLinks           = 12
            OwnerPrincipal         = "hr-admin@contoso.com.au"
        },
        [PSCustomObject]@{
            SiteName               = "Executive Board Pack 2023"
            SiteUrl                = "https://contosoau.sharepoint.com/sites/board-2023"
            SiteTemplate           = "GROUP#0"
            LastActivityDate       = $today.AddDays(-540).ToString("yyyy-MM-dd")
            FileCount              = 915
            StorageUsedMB          = 3120.0
            ExternalSharingEnabled = $true
            SensitivityLabel       = ""
            AnonymousLinks         = 1
            OrgWideLinks           = 4
            OwnerPrincipal         = "cosec@contoso.com.au"
        },
        [PSCustomObject]@{
            SiteName               = "Finance & Tax Compliance"
            SiteUrl                = "https://contosoau.sharepoint.com/sites/finance-tax"
            SiteTemplate           = "TEAMCHANNEL#1"
            LastActivityDate       = $today.AddDays(-5).ToString("yyyy-MM-dd")
            FileCount              = 8340
            StorageUsedMB          = 28900.2
            ExternalSharingEnabled = $false
            SensitivityLabel       = "Confidential"
            AnonymousLinks         = 0
            OrgWideLinks           = 7
            OwnerPrincipal         = "cfo-office@contoso.com.au"
        },
        [PSCustomObject]@{
            SiteName               = "Legacy CRM Migration Staging"
            SiteUrl                = "https://contosoau.sharepoint.com/sites/legacy-crm-2022"
            SiteTemplate           = "STS#3"
            LastActivityDate       = $today.AddDays(-780).ToString("yyyy-MM-dd")
            FileCount              = 1640
            StorageUsedMB          = 6410.8
            ExternalSharingEnabled = $false
            SensitivityLabel       = ""
            AnonymousLinks         = 0
            OrgWideLinks           = 2
            OwnerPrincipal         = "it-ops@contoso.com.au"
        },
        [PSCustomObject]@{
            SiteName               = "Company Intranet Hub"
            SiteUrl                = "https://contosoau.sharepoint.com/sites/intranet"
            SiteTemplate           = "SITEPAGEPUBLISHING#0"
            LastActivityDate       = $today.AddDays(-1).ToString("yyyy-MM-dd")
            FileCount              = 1240
            StorageUsedMB          = 4200.0
            ExternalSharingEnabled = $false
            SensitivityLabel       = "General"
            AnonymousLinks         = 0
            OrgWideLinks           = 0
            OwnerPrincipal         = "comms@contoso.com.au"
        },
        [PSCustomObject]@{
            SiteName               = "Vendor Proposals & Tenders"
            SiteUrl                = "https://contosoau.sharepoint.com/sites/vendor-tenders"
            SiteTemplate           = "GROUP#0"
            LastActivityDate       = $today.AddDays(-410).ToString("yyyy-MM-dd")
            FileCount              = 2190
            StorageUsedMB          = 8750.4
            ExternalSharingEnabled = $true
            SensitivityLabel       = ""
            AnonymousLinks         = 5
            OrgWideLinks           = 9
            OwnerPrincipal         = "procurement@contoso.com.au"
        }
    )

    $results = [System.Collections.Generic.List[PSCustomObject]]::new()
    foreach ($item in $rawSamples) {
        $lastActive = [datetime]::ParseExact($item.LastActivityDate, "yyyy-MM-dd", $null)
        $daysInactive = [int](($today - $lastActive).TotalDays)
        $isStale = $daysInactive -gt $StaleThresholdDays
        $hasLabel = -not [string]::IsNullOrWhiteSpace($item.SensitivityLabel)

        $risk = Get-SiteRiskAssessment `
            -AnonymousLinks $item.AnonymousLinks `
            -OrgWideLinks $item.OrgWideLinks `
            -IsStale $isStale `
            -ExternalSharingEnabled $item.ExternalSharingEnabled `
            -HasSensitivityLabel $hasLabel

        $results.Add([PSCustomObject]@{
            SiteName               = $item.SiteName
            SiteUrl                = $item.SiteUrl
            SiteTemplate           = $item.SiteTemplate
            LastActivityDate       = $item.LastActivityDate
            DaysSinceLastActivity  = $daysInactive
            IsStaleROT             = $isStale
            FileCount              = $item.FileCount
            StorageUsedMB          = $item.StorageUsedMB
            ExternalSharingEnabled = $item.ExternalSharingEnabled
            SensitivityLabel       = if ($hasLabel) { $item.SensitivityLabel } else { "None" }
            AnonymousLinks         = $item.AnonymousLinks
            OrgWideLinks           = $item.OrgWideLinks
            OwnerPrincipal         = $item.OwnerPrincipal
            RiskLevel              = $risk.RiskLevel
            RiskScore              = $risk.RiskScore
            RiskFactors            = $risk.RiskFactors
            RecommendedAction      = $risk.RecommendedAction
        })
    }

    return $results
}

function Invoke-LiveGraphAudit {
    param(
        [int]$StaleThresholdDays,
        [int]$SiteLimit,
        [bool]$AuditPersonalSites
    )

    $requiredModules = @("Microsoft.Graph.Authentication", "Microsoft.Graph.Sites")
    foreach ($mod in $requiredModules) {
        if (-not (Get-Module -ListAvailable -Name $mod)) {
            throw "Required module '$mod' is not installed. Run: Install-Module Microsoft.Graph -Scope CurrentUser"
        }
    }

    Write-Host "[*] Connecting to Microsoft Graph with read-only scopes: $($RequiredScopes -join ', ')" -ForegroundColor Yellow
    Connect-MgGraph -Scopes $RequiredScopes -NoWelcome

    try {
        # 1. Fetch SharePoint site usage report (read-only) for activity & file metrics
        Write-Host "[*] Fetching SharePoint 30-day usage report (read-only)..." -ForegroundColor Yellow
        $usageLookup = @{}
        try {
            $tempCsv = [System.IO.Path]::GetTempFileName()
            Invoke-MgGraphRequest -Method GET `
                -Uri "https://graph.microsoft.com/v1.0/reports/getSharePointSiteUsageDetail(period='D30')" `
                -OutputFilePath $tempCsv

            $usageRows = Import-Csv -Path $tempCsv
            Remove-Item -Path $tempCsv -Force -ErrorAction SilentlyContinue

            foreach ($row in $usageRows) {
                $urlKey = ($row.'Site URL' ?? "").TrimEnd('/').ToLowerInvariant()
                if (-not [string]::IsNullOrWhiteSpace($urlKey)) {
                    $usageLookup[$urlKey] = $row
                }
            }
            Write-Host "    Loaded usage metrics for $($usageLookup.Count) sites." -ForegroundColor DarkGray
        }
        catch {
            Write-Warning "Could not retrieve SharePoint usage report (continuing with site-level metadata): $_"
        }

        # 2. Enumerate SharePoint sites (read-only)
        Write-Host "[*] Enumerating SharePoint sites..." -ForegroundColor Yellow
        $allSites = [System.Collections.Generic.List[object]]::new()
        $nextUri = "https://graph.microsoft.com/v1.0/sites?search=*&`$top=200"

        while ($nextUri) {
            $resp = Invoke-MgGraphRequest -Method GET -Uri $nextUri
            if ($resp.value) {
                foreach ($s in $resp.value) {
                    $webUrl = $s.webUrl ?? ""
                    if (-not $AuditPersonalSites -and $webUrl -match "-my\.sharepoint\.com/personal/") {
                        continue
                    }
                    $allSites.Add($s)
                    if ($SiteLimit -gt 0 -and $allSites.Count -ge $SiteLimit) {
                        break
                    }
                }
            }
            if ($SiteLimit -gt 0 -and $allSites.Count -ge $SiteLimit) {
                break
            }
            $nextUri = $resp.'@odata.nextLink'
        }

        Write-Host "    Found $($allSites.Count) site(s) to audit." -ForegroundColor DarkGray

        $today = (Get-Date).Date
        $results = [System.Collections.Generic.List[PSCustomObject]]::new()
        $index = 0

        foreach ($site in $allSites) {
            $index++
            $siteId = $site.id
            $siteName = if ([string]::IsNullOrWhiteSpace($site.displayName)) { $site.name } else { $site.displayName }
            $siteUrl = ($site.webUrl ?? "").TrimEnd('/')
            Write-Progress -Activity "Auditing SharePoint Sites (Read-Only)" -Status "[$index/$($allSites.Count)] $siteName" -PercentComplete (($index / [Math]::Max(1, $allSites.Count)) * 100)

            $usage = $usageLookup[$siteUrl.ToLowerInvariant()]
            $lastActivityStr = if ($usage -and -not [string]::IsNullOrWhiteSpace($usage.'Last Activity Date')) {
                $usage.'Last Activity Date'
            }
            elseif ($site.lastModifiedDateTime) {
                ([datetime]$site.lastModifiedDateTime).ToString("yyyy-MM-dd")
            }
            else {
                ""
            }

            $daysInactive = 0
            $isStale = $false
            if (-not [string]::IsNullOrWhiteSpace($lastActivityStr)) {
                try {
                    $lastDate = [datetime]::Parse($lastActivityStr).Date
                    $daysInactive = [int](($today - $lastDate).TotalDays)
                    $isStale = $daysInactive -gt $StaleThresholdDays
                }
                catch {
                    $daysInactive = 0
                }
            }

            $fileCount = if ($usage -and $usage.'File Count') { [int]$usage.'File Count' } else { 0 }
            $storageMB = if ($usage -and $usage.'Storage Used (Byte)') { [Math]::Round(([double]$usage.'Storage Used (Byte)') / 1MB, 2) } else { 0.0 }
            $siteTemplate = if ($usage -and $usage.'Root Web Template') { $usage.'Root Web Template' } else { "Unknown" }
            $ownerPrincipal = if ($usage -and $usage.'Owner Principal Name') { $usage.'Owner Principal Name' } else { "Unknown" }

            $externalSharingEnabled = $false
            if ($usage -and $usage.'External Sharing') {
                $externalSharingEnabled = $usage.'External Sharing' -match "True|Yes|External"
            }

            # Check sensitivity label via Graph site details (read-only)
            $sensitivityLabel = "None"
            try {
                $siteDetail = Invoke-MgGraphRequest -Method GET -Uri "https://graph.microsoft.com/v1.0/sites/$siteId`?`$select=id,displayName,sensitivityLabel"
                if ($siteDetail.sensitivityLabel -and $siteDetail.sensitivityLabel.displayName) {
                    $sensitivityLabel = $siteDetail.sensitivityLabel.displayName
                }
            }
            catch {
                # sensitivityLabel property may not be populated on all tenants/SKUs
            }
            $hasLabel = $sensitivityLabel -ne "None" -and -not [string]::IsNullOrWhiteSpace($sensitivityLabel)

            # Audit drives & top-level / root sharing permissions (read-only)
            $anonymousLinks = 0
            $orgWideLinks = 0
            try {
                $drivesResp = Invoke-MgGraphRequest -Method GET -Uri "https://graph.microsoft.com/v1.0/sites/$siteId/drives?`$select=id,name"
                foreach ($drive in ($drivesResp.value ?? @())) {
                    $driveId = $drive.id
                    $rootChildrenUri = "https://graph.microsoft.com/v1.0/drives/$driveId/root/children?`$select=id,name,shared&`$top=100"
                    $itemsResp = Invoke-MgGraphRequest -Method GET -Uri $rootChildrenUri
                    foreach ($driveItem in ($itemsResp.value ?? @())) {
                        if ($null -eq $driveItem.shared) { continue }
                        try {
                            $permsResp = Invoke-MgGraphRequest -Method GET -Uri "https://graph.microsoft.com/v1.0/drives/$driveId/items/$($driveItem.id)/permissions"
                            foreach ($perm in ($permsResp.value ?? @())) {
                                if ($perm.link -and $perm.link.scope -eq "anonymous") {
                                    $anonymousLinks++
                                }
                                elseif ($perm.link -and $perm.link.scope -eq "organization") {
                                    $orgWideLinks++
                                }
                                elseif ($perm.grantedToV2 -and $perm.grantedToV2.siteGroup -and $perm.grantedToV2.siteGroup.displayName -match "Everyone except external users") {
                                    $orgWideLinks++
                                }
                            }
                        }
                        catch {
                            Write-Verbose "Unable to read permissions for item $($driveItem.id) in drive $driveId : $_"
                        }
                    }
                }
            }
            catch {
                Write-Warning "Unable to enumerate drives for site '$siteName' ($siteUrl): $_"
            }

            $risk = Get-SiteRiskAssessment `
                -AnonymousLinks $anonymousLinks `
                -OrgWideLinks $orgWideLinks `
                -IsStale $isStale `
                -ExternalSharingEnabled $externalSharingEnabled `
                -HasSensitivityLabel $hasLabel

            $results.Add([PSCustomObject]@{
                SiteName               = $siteName
                SiteUrl                = $siteUrl
                SiteTemplate           = $siteTemplate
                LastActivityDate       = if ($lastActivityStr) { $lastActivityStr } else { "Unknown" }
                DaysSinceLastActivity  = $daysInactive
                IsStaleROT             = $isStale
                FileCount              = $fileCount
                StorageUsedMB          = $storageMB
                ExternalSharingEnabled = $externalSharingEnabled
                SensitivityLabel       = $sensitivityLabel
                AnonymousLinks         = $anonymousLinks
                OrgWideLinks           = $orgWideLinks
                OwnerPrincipal         = $ownerPrincipal
                RiskLevel              = $risk.RiskLevel
                RiskScore              = $risk.RiskScore
                RiskFactors            = $risk.RiskFactors
                RecommendedAction      = $risk.RecommendedAction
            })
        }

        Write-Progress -Activity "Auditing SharePoint Sites (Read-Only)" -Completed
        return $results
    }
    finally {
        Disconnect-MgGraph -ErrorAction SilentlyContinue | Out-Null
    }
}

function Export-AuditReports {
    param(
        [System.Collections.Generic.List[PSCustomObject]]$Results,
        [string]$TargetDir,
        [int]$StaleThresholdDays,
        [bool]$IsSample
    )

    if (-not (Test-Path -Path $TargetDir)) {
        New-Item -ItemType Directory -Path $TargetDir -Force | Out-Null
    }

    $sorted = $Results | Sort-Object -Property RiskScore -Descending
    $csvPath = Join-Path -Path $TargetDir -ChildPath "copilot-oversharing-report.csv"
    $mdPath = Join-Path -Path $TargetDir -ChildPath "copilot-oversharing-summary.md"

    $sorted | Export-Csv -Path $csvPath -NoTypeInformation -Encoding UTF8

    $totalSites = $sorted.Count
    $highRisk = @($sorted | Where-Object { $_.RiskLevel -eq "High" }).Count
    $medRisk = @($sorted | Where-Object { $_.RiskLevel -eq "Medium" }).Count
    $lowRisk = @($sorted | Where-Object { $_.RiskLevel -eq "Low" }).Count
    $totalAnon = ($sorted | Measure-Object -Property AnonymousLinks -Sum).Sum
    $totalOrgWide = ($sorted | Measure-Object -Property OrgWideLinks -Sum).Sum
    $staleCount = @($sorted | Where-Object { $_.IsStaleROT -eq $true }).Count
    $unlabeledCount = @($sorted | Where-Object { $_.SensitivityLabel -eq "None" }).Count
    $timestamp = (Get-Date).ToUniversalTime().ToString("yyyy-MM-dd HH:mm 'UTC'")
    $modeLabel = if ($IsSample) { "SampleMode (Offline Synthetic Preview)" } else { "Live Read-Only Microsoft Graph Audit" }

    $md = [System.Text.StringBuilder]::new()
    [void]$md.AppendLine("# Microsoft 365 Copilot Oversharing Audit Summary")
    [void]$md.AppendLine("")
    [void]$md.AppendLine("- **Generated:** $timestamp")
    [void]$md.AppendLine("- **Execution Mode:** $modeLabel")
    [void]$md.AppendLine("- **Stale ROT Threshold:** > $StaleThresholdDays days inactive")
    [void]$md.AppendLine("")
    [void]$md.AppendLine("## Executive Metrics")
    [void]$md.AppendLine("")
    [void]$md.AppendLine("| Metric | Count |")
    [void]$md.AppendLine("| --- | ---: |")
    [void]$md.AppendLine("| Total Sites Audited | $totalSites |")
    [void]$md.AppendLine("| High-Risk Sites | $highRisk |")
    [void]$md.AppendLine("| Medium-Risk Sites | $medRisk |")
    [void]$md.AppendLine("| Low-Risk Sites | $lowRisk |")
    [void]$md.AppendLine("| Anonymous Sharing Links (Anyone) | $totalAnon |")
    [void]$md.AppendLine("| Org-Wide Sharing Links (EEEU / Org) | $totalOrgWide |")
    [void]$md.AppendLine("| Stale ROT Sites (>$StaleThresholdDays days) | $staleCount |")
    [void]$md.AppendLine("| Sites Missing Sensitivity Labels | $unlabeledCount |")
    [void]$md.AppendLine("")
    [void]$md.AppendLine("## Site Risk Breakdown")
    [void]$md.AppendLine("")
    [void]$md.AppendLine("| Site Name | Risk | Score | Anon Links | Org Links | Stale ROT | Sensitivity Label | Recommended Action |")
    [void]$md.AppendLine("| --- | --- | ---: | ---: | ---: | --- | --- | --- |")

    foreach ($row in $sorted) {
        $staleLabel = if ($row.IsStaleROT) { "Yes ($($row.DaysSinceLastActivity)d)" } else { "No" }
        [void]$md.AppendLine("| $($row.SiteName) | **$($row.RiskLevel)** | $($row.RiskScore) | $($row.AnonymousLinks) | $($row.OrgWideLinks) | $staleLabel | $($row.SensitivityLabel) | $($row.RecommendedAction) |")
    }

    [void]$md.AppendLine("")
    [void]$md.AppendLine("## Governance Alignment (ACSC Essential Eight & Privacy Act APP 11)")
    [void]$md.AppendLine("")
    [void]$md.AppendLine("- **ACSC Essential Eight (Restrict Administrative & Access Privileges):** Eliminating `Anonymous` and broad `Everyone except external users` permissions enforces least-privilege access before Copilot indexes content.")
    [void]$md.AppendLine("- **Privacy Act 1988 — APP 11 (Security of Personal Information):** Auditing unlabelled HR, Payroll, and Board sites prevents accidental internal disclosure of sensitive PII via Copilot prompts.")
    [void]$md.AppendLine("- **Recommended Next Steps:** Apply SharePoint Restricted Content Discovery (RCD) to high-risk or stale ROT sites, revoke anonymous links, and enforce Microsoft Purview sensitivity labels before enabling Copilot licenses.")

    $md.ToString() | Out-File -FilePath $mdPath -Encoding UTF8

    Write-Host ""
    Write-Host "[+] Audit complete." -ForegroundColor Green
    Write-Host "    CSV Report : $csvPath" -ForegroundColor White
    Write-Host "    MD Summary : $mdPath" -ForegroundColor White
    Write-Host "    Sites: $totalSites | High: $highRisk | Medium: $medRisk | Low: $lowRisk" -ForegroundColor Cyan
}

# --- Main Execution ---
Write-Banner

if ($DryRun) {
    Write-Host "[DRY RUN] No Microsoft Graph connection will be made and no files will be written." -ForegroundColor Yellow
    Write-Host "  OutputPath           : $OutputPath"
    Write-Host "  StaleDays            : $StaleDays"
    Write-Host "  MaxSites             : $(if ($MaxSites -eq 0) { 'Unlimited' } else { $MaxSites })"
    Write-Host "  IncludePersonalSites : $IncludePersonalSites"
    Write-Host "  SampleMode           : $SampleMode"
    Write-Host "  Graph Scopes (RO)    : $($RequiredScopes -join ', ')"
    Write-Host "  Planned Graph GETs   :"
    Write-Host "    - GET /v1.0/reports/getSharePointSiteUsageDetail(period='D30')"
    Write-Host "    - GET /v1.0/sites?search=*"
    Write-Host "    - GET /v1.0/sites/{siteId}?`$select=id,displayName,sensitivityLabel"
    Write-Host "    - GET /v1.0/sites/{siteId}/drives"
    Write-Host "    - GET /v1.0/drives/{driveId}/root/children"
    Write-Host "    - GET /v1.0/drives/{driveId}/items/{itemId}/permissions"
    Write-Host ""
    exit 0
}

if ($SampleMode) {
    Write-Host "[*] Running in -SampleMode (offline synthetic dataset)..." -ForegroundColor Yellow
    $auditResults = Get-SampleAuditData -StaleThresholdDays $StaleDays
    Export-AuditReports -Results $auditResults -TargetDir $OutputPath -StaleThresholdDays $StaleDays -IsSample $true
}
else {
    $auditResults = Invoke-LiveGraphAudit -StaleThresholdDays $StaleDays -SiteLimit $MaxSites -AuditPersonalSites $IncludePersonalSites.IsPresent
    Export-AuditReports -Results $auditResults -TargetDir $OutputPath -StaleThresholdDays $StaleDays -IsSample $false
}
