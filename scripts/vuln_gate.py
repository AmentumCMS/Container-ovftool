#!/usr/bin/env python3
"""Fail if Trivy/Grype JSON reports contain fixable CRITICAL/HIGH findings.

Usage: vuln_gate.py <scan-results-dir>
Findings suppressed via .trivyignore / .grype.yaml are already excluded by the
scanners. Set VULN_GATE_MODE=warn to report without failing.
"""
import json
import os
import sys
from pathlib import Path

BLOCKING = {"CRITICAL", "HIGH"}


def trivy_findings(path):
    data = json.loads(path.read_text())
    for result in data.get("Results", []):
        for v in result.get("Vulnerabilities", []) or []:
            if str(v.get("Severity", "")).upper() in BLOCKING and v.get("FixedVersion"):
                yield (v["VulnerabilityID"], v.get("PkgName"), v.get("InstalledVersion"), v["FixedVersion"])


def grype_findings(path):
    data = json.loads(path.read_text())
    for m in data.get("matches", []) or []:
        vuln = m.get("vulnerability", {})
        fix = vuln.get("fix", {})
        if str(vuln.get("severity", "")).upper() in BLOCKING and fix.get("state") == "fixed":
            art = m.get("artifact", {})
            yield (vuln.get("id"), art.get("name"), art.get("version"), ",".join(fix.get("versions", [])))


def main():
    root = Path(sys.argv[1])
    failures = 0
    for tool, fn in (("trivy", trivy_findings), ("grype", grype_findings)):
        for jf in sorted((root / tool).glob("*.json")):
            try:
                findings = sorted(set(fn(jf)))
            except (ValueError, KeyError) as e:
                print(f"ERROR: cannot parse {jf}: {e}")
                failures += 1
                continue
            for vid, pkg, ver, fixed in findings:
                print(f"{tool}: {jf.stem}: {vid} {pkg} {ver} -> fixed in {fixed}")
            failures += len(findings)

    if failures:
        print(f"\n{failures} fixable CRITICAL/HIGH finding(s).")
        if os.environ.get("VULN_GATE_MODE", "fail") != "warn":
            return 1
    else:
        print("No fixable CRITICAL/HIGH findings.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
