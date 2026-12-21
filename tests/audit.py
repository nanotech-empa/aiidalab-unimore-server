"""Review staged Git objects only. Refuse unrecognised paths and common leaks."""
from pathlib import Path
import ipaddress
import re
import subprocess
import sys

allowed = set("""
.gitignore AGENTS.md README.md lab
docs/operations.md docs/next.md docs/https.md
lib/vm.sh lib/prepare.sh lib/provision.sh lib/connect.sh lib/open.sh lib/pause.sh
lib/https.sh lib/web.py
guest/accounting.sh guest/compute.sh guest/configure-pilot.sh guest/hub.sh
guest/test-job.py guest/cgroup.conf guest/slurm.conf guest/values.yaml
tests/audit.py tests/job.sh tests/persistence.sh
""".split())
local = {"127.0.0.1", "192.168.241.0", "192.168.241.1", "192.168.241.2"}
rules = [
    r'-----BEGIN [A-Z0-9 ]*(?:KEY|CERTIFICATE)-----',
    r'(?:gh[pousr]_|github_pat_|xox[baprs]-)[\w-]{15,}',
    r'(?:ssh-(?:rsa|ed25519)|ecdsa-sha2-[\w-]+)\s+[A-Za-z0-9+/]{30,}',
    r'(?i)\b(?:password|passwd|secret|token|api_key)\s*[:=]\s*(?!/dev/stdin\b)["\x27]?[\da-z+/_\-.]{10,}',
    r'\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[a-zA-Z]{2,}\b',
    r'://[^/\s]+:[^/\s]+@',
    r'(?<![a-zA-Z0-9])/(Users|home)/(?!jovyan\b|pilot\b)[A-Za-z0-9_-]+',
    r'(?i)\b(?:bearer\s+|authorization:\s*)[a-z0-9._-]{12,}',
    r'\b[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}\b',
]


def git(*args):
    return subprocess.check_output(['git', *args], cwd=Path(__file__).resolve().parents[1])


def unsafe(line):
    if any(re.search(rule, line) for rule in rules):
        return True
    for value in re.findall(r'(?<![.\d])(?:\d{1,3}\.){3}\d{1,3}(?![.\d])', line):
        try:
            ipaddress.ip_address(value)
        except ValueError:
            continue
        if value not in local:
            return True
    return False


def main():
    if not unsafe('ghp_' + 'X'*36) or not unsafe('password=' + 'X'*20):
        sys.exit("Audit self-test failed")
    index = git('ls-files', '--stage', '-z').decode().strip('\0').split('\0')
    files = {}
    for entry in index:
        mode, sha, stage, path = entry.split(maxsplit=3)
        if path not in allowed or mode not in ('100644', '100755') or stage != '0':
            sys.exit("Unexpected index entry. Review locally.")
        files[path] = sha
    if set(files) != allowed:
        sys.exit("Missing expected files")
    issues = []
    for path, sha in files.items():
        raw = git("cat-file", "blob", sha)
        if b'\x00' in raw or len(raw)>50000:
            sys.exit("Unexpected binary or large object")
        for number, line in enumerate(raw.decode('utf-8').splitlines(), 1):
            if unsafe(line):
                issues.append(f"{path} line {number}")
    if issues:
        sys.exit("Review before publishing\n" + "\n".join(issues))
    print("Index checked:",len(files),"text files. Manual review still required.")


if __name__ == '__main__':
    main()
