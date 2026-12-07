#!/usr/bin/env python3
"""
Validate and preview the M365 Copilot Oversharing Audit sample outputs.

Allows developers and security architects on Linux/macOS/Windows to verify the
CSV schema, deterministic risk-scoring logic, and Markdown executive summary
without connecting to a live Microsoft 365 tenant or requiring PowerShell.
"""

from __future__ import annotations

import csv
import sys
from pathlib import Path

EXPECTED_COLUMNS = [
    "SiteName",
    "SiteUrl",
    "SiteTemplate",
    "LastActivityDate",
    "DaysSinceLastActivity",
    "IsStaleROT",
    "FileCount",
    "StorageUsedMB",
    "ExternalSharingEnabled",
    "SensitivityLabel",
    "AnonymousLinks",
    "OrgWideLinks",
    "OwnerPrincipal",
    "RiskLevel",
    "RiskScore",
    "RiskFactors",
    "RecommendedAction",
]


def compute_expected_score(row: dict[str, str]) -> tuple[int, str]:
    anon = int(row["AnonymousLinks"])
    org = int(row["OrgWideLinks"])
    ext = row["ExternalSharingEnabled"].lower() == "true"
    has_label = row["SensitivityLabel"].strip() not in ("", "None")
    stale = row["IsStaleROT"].lower() == "true"

    score = 0
    if anon > 0:
        score += 40
    if org > 0:
        score += 25
    if ext:
        score += 15
    if not has_label:
        score += 15
    if stale:
        score += 15

    if anon > 0 or score >= 50:
        level = "High"
    elif score >= 25:
        level = "Medium"
    else:
        level = "Low"
    return score, level


def main() -> int:
    repo_root = Path(__file__).resolve().parent.parent
    csv_path = repo_root / "examples" / "sample-report.csv"
    md_path = repo_root / "examples" / "sample-summary.md"

    if not csv_path.exists() or not md_path.exists():
        print(f"ERROR: Missing sample files in {repo_root / 'examples'}", file=sys.stderr)
        return 1

    with csv_path.open("r", encoding="utf-8", newline="") as f:
        reader = csv.DictReader(f)
        if reader.fieldnames != EXPECTED_COLUMNS:
            print(
                f"ERROR: CSV columns mismatch.\nExpected: {EXPECTED_COLUMNS}\nActual:   {reader.fieldnames}",
                file=sys.stderr,
            )
            return 1

        rows = list(reader)

    if not rows:
        print("ERROR: sample-report.csv contains no data rows.", file=sys.stderr)
        return 1

    for idx, row in enumerate(rows, start=1):
        expected_score, expected_level = compute_expected_score(row)
        actual_score = int(row["RiskScore"])
        actual_level = row["RiskLevel"]
        if actual_score != expected_score or actual_level != expected_level:
            print(
                f"ERROR: Row {idx} ({row['SiteName']}) score/level mismatch: "
                f"expected ({expected_score}, {expected_level}), got ({actual_score}, {actual_level})",
                file=sys.stderr,
            )
            return 1

    md_text = md_path.read_text(encoding="utf-8")
    for row in rows:
        if row["SiteName"] not in md_text:
            print(f"ERROR: Site '{row['SiteName']}' missing from sample-summary.md", file=sys.stderr)
            return 1

    print("Sample Report Validation PASSED")
    print(f"  Rows validated : {len(rows)}")
    print(f"  High Risk      : {sum(1 for r in rows if r['RiskLevel'] == 'High')}")
    print(f"  Medium Risk    : {sum(1 for r in rows if r['RiskLevel'] == 'Medium')}")
    print(f"  Low Risk       : {sum(1 for r in rows if r['RiskLevel'] == 'Low')}")
    print("\n--- Preview: examples/sample-summary.md ---\n")
    print(md_text)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
