import collections
import json
import sys

data = json.load(open(sys.argv[1], encoding="utf-8"))
counts = collections.Counter()
for result in data.get("Results") or []:
    for vuln in result.get("Vulnerabilities") or []:
        counts[vuln["Severity"]] += 1
for severity in ("CRITICAL", "HIGH", "MEDIUM", "LOW", "UNKNOWN"):
    print(f"{severity}: {counts[severity]}")
# Числа считаются по всем найденным записям, не только уникальным CVE.
