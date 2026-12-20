#!/usr/bin/env python3
"""Small advisory scan of Git metadata, history patches, and tracked text."""
from __future__ import annotations

import ipaddress
import re
import subprocess
import os
from pathlib import Path

EMAIL = re.compile(r"(?i)\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b")
IPV4 = re.compile(r"(?<![\w.])(?:\d{1,3}\.){3}\d{1,3}(?![\w.])")
PATHS = (
    re.compile(r"/Users/[A-Za-z0-9._-]+(?=/|$)"),
    re.compile(r"/home/[A-Za-z0-9._-]+(?=/|$)"),
    re.compile(r"(?i)\b[A-Z]:\\Users\\[A-Za-z0-9._-]+(?=\\|$)"),
)
NOREPLY = {"users.noreply.github.com", "noreply.github.com"}
TEXT_SUFFIXES = {".rb", ".yml", ".yaml", ".json", ".md", ".toml", ".txt",
                 ".sh", ".py", ".plist", ".xml", ".properties", ".conf"}


def git(*args: str) -> str:
    return subprocess.check_output(["git", *args], text=True, stderr=subprocess.DEVNULL)


def inspect_line(line: str) -> list[str]:
    hits = []
    for pattern in PATHS:
        if pattern.search(line):
            hits.append("personal filesystem path")
            break
    for match in EMAIL.finditer(line):
        domain = match.group(0).rsplit("@", 1)[-1].lower()
        if domain not in NOREPLY and domain not in {"example.com", "example.org", "example.test", "example.invalid", "localhost"} and not domain.endswith((".example", ".test", ".invalid")):
            hits.append("email address")
            break
    for match in IPV4.finditer(line):
        # Version strings such as 7.5.2.3-beta are not network addresses.
        start, end = match.span()
        suffix = line[end:]
        prefix = line[:start]
        if re.match(r"[-+](?:alpha|beta|rc|pre)\b", suffix, re.IGNORECASE) or re.search(r"(?i)\bv$", prefix):
            continue
        try:
            if ipaddress.ip_address(match.group(0)).is_global:
                hits.append("public IPv4 literal")
                break
        except ValueError:
            pass
    return hits


def main() -> int:
    findings: set[tuple[str, str, str]] = set()
    commits = git("log", "--all", "--format=%H%x09%ae%x09%ce").splitlines()

    for row in commits:
        parts = row.split("\t")
        if len(parts) != 3:
            continue
        sha, author, committer = parts
        for role, address in (("author", author), ("committer", committer)):
            domain = address.rsplit("@", 1)[-1].lower() if "@" in address else ""
            if domain not in NOREPLY:
                findings.add((sha[:12], "commit metadata", f"{role} email domain: {domain or 'unknown'}"))

    # Scan added and removed patch lines across every reachable commit.
    patch = git("log", "--all", "--format=COMMIT %H", "--no-ext-diff", "--no-color", "-p", "--")
    sha, filename = "unknown", "unknown"
    for line in patch.splitlines():
        if line.startswith("COMMIT "):
            sha = line[7:19]
        elif line.startswith("+++ b/") or line.startswith("--- a/"):
            filename = line[6:]
        elif line.startswith(("+", "-")) and not line.startswith(("+++", "---")):
            for kind in inspect_line(line[1:]):
                findings.add((sha, filename, kind))

    # Also inspect the current tracked text snapshot (including unmodified lines).
    for name in filter(None, git("ls-files", "-z").split("\0")):
        path = Path(name)
        if path.suffix.lower() not in TEXT_SUFFIXES:
            continue
        try:
            raw = path.read_bytes()
            if len(raw) > 1_000_000 or b"\0" in raw:
                continue
            lines = raw.decode("utf-8").splitlines()
        except (OSError, UnicodeDecodeError):
            continue
        for number, line in enumerate(lines, 1):
            for kind in inspect_line(line):
                findings.add(("current", f"{name}:{number}", kind))

    print("## Privacy audit (advisory)")
    print(f"Reviewed {len(commits)} commits, their patches, and tracked text files.")
    print(f"Items to review: {len(findings)}. Matched values are not printed.")
    for sha, location, kind in sorted(findings)[:100]:
        print(f"- {kind}: {sha} {location}")
    if len(findings) > 100:
        print(f"- ... {len(findings) - 100} additional item(s) omitted")

    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:
        with Path(summary).open("a", encoding="utf-8") as handle:
            handle.write("## Privacy audit (advisory)\n")
            handle.write(f"Reviewed {len(commits)} commits, their patches, and tracked text files.\n")
            handle.write(f"Items to review: **{len(findings)}**. Matched values are not printed.\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
