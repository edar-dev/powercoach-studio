#!/usr/bin/env python3
"""Convert one CA34 or CA09 TAP run into the machine-readable suite evidence artifact.

Pass requires: exit 0, a plan line, exactly the planned number of
sequentially numbered test lines, and no failing, skipped or TODO test. Anything else is Fail;
a missing suite file is Blocked; an unreachable database is Not Run.
"""
from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import json
import re
from pathlib import Path

PLAN = re.compile(r"^1\.\.(\d+)$")
TEST = re.compile(r"^(not ok|ok) (\d+)(?:(?: -)? (.*))?$")
IDS = re.compile(r"^\[([^\]]+)\]")
NOT_EXECUTED = re.compile(r"(?:^|\s)#\s*(?:SKIP|TODO)\b", re.IGNORECASE)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--suite-id", required=True)
    ap.add_argument("--suite-file", required=True, type=Path)
    ap.add_argument("--repo-root", required=True, type=Path)
    ap.add_argument("--tap", required=True, type=Path)
    ap.add_argument("--exit-code", required=True, type=int)
    ap.add_argument("--out", required=True, type=Path)
    ap.add_argument("--log-name", required=True)
    ap.add_argument("--commit-sha", default="")
    ap.add_argument("--pr-head-sha", default="")
    ap.add_argument("--server-version", default="")
    ap.add_argument("--server-version-num", default="")
    ap.add_argument("--started-at", required=True)
    ap.add_argument("--db-available", choices=["true", "false"], default="true")
    args = ap.parse_args()

    payload = {
        "suite_id": args.suite_id,
        "suite_kind": "pgtap" if args.suite_file.suffix == ".sql" else "deno-test",
        "source_file": str(args.suite_file.relative_to(args.repo_root)) if args.suite_file.is_absolute() else str(args.suite_file),
        "source_sha256": hashlib.sha256(args.suite_file.read_bytes()).hexdigest() if args.suite_file.is_file() else None,
        "commit_sha": args.commit_sha,
        "pr_head_sha": args.pr_head_sha,
        "runtime": {"postgres_server_version": args.server_version,
                    "postgres_server_version_num": args.server_version_num},
        "started_at": args.started_at,
        "finished_at": dt.datetime.now(dt.timezone.utc).isoformat(timespec="milliseconds"),
        "psql_exit_code": args.exit_code,
        "evidence_log": args.log_name,
    }
    tests: list[dict] = []
    planned = None
    problems: list[str] = []
    if args.tap.is_file():
        for line in args.tap.read_text(encoding="utf-8", errors="replace").splitlines():
            line = line.rstrip()
            if (m := PLAN.match(line)) and planned is None:
                planned = int(m.group(1))
            elif m := TEST.match(line):
                desc = (m.group(3) or "").strip()
                ids = [x.strip() for x in IDS.match(desc).group(1).split(",")] if IDS.match(desc) else []
                # A skipped or TODO test is reported as "ok" in TAP but proves nothing.
                ok = m.group(1) == "ok" and not NOT_EXECUTED.search(desc)
                tests.append({"n": int(m.group(2)), "ok": ok, "description": desc, "test_ids": ids})

    if not args.suite_file.is_file():
        status = "Blocked"
        problems.append("suite file is missing")
    elif args.db_available != "true":
        status = "Not Run"
        problems.append("database unavailable")
    else:
        if args.exit_code != 0:
            problems.append(f"runner exited {args.exit_code}")
        if planned is None:
            problems.append("no TAP plan line")
        elif planned != len(tests):
            problems.append(f"planned {planned} tests but executed {len(tests)}")
        if [t["n"] for t in tests] != list(range(1, len(tests) + 1)):
            problems.append("test numbering is not sequential")
        if not tests:
            problems.append("no tests executed")
        if any(not t["ok"] for t in tests):
            problems.append(f"{sum(not t['ok'] for t in tests)} failing tests")
        status = "Pass" if not problems else "Fail"

    payload.update(
        status=status,
        planned=planned or 0,
        executed=len(tests),
        passed=sum(t["ok"] for t in tests),
        failed=sum(not t["ok"] for t in tests),
        tests=tests,
        covered_test_ids=sorted({i for t in tests for i in t["test_ids"]}),
        problems=problems,
    )
    args.out.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")
    print(f"{args.suite_id} {status}: {payload['passed']}/{payload['planned']} passed"
          + (f" ({'; '.join(problems)})" if problems else ""))
    return 0 if status == "Pass" else 1


if __name__ == "__main__":
    raise SystemExit(main())
