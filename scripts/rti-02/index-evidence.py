#!/usr/bin/env python3
"""Write evidence-index.json: every retained evidence file, its SHA-256 and the commit that produced it.

Logs, catalogs and TAP streams cannot name a commit themselves, so the index does it for them. A
JSON artifact that names another commit or PR head makes the index fail.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import sys
from pathlib import Path

INDEX = "evidence-index.json"


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--evidence-dir", required=True, type=Path)
    parser.add_argument("--since", required=True, type=int, help="harness start, epoch seconds")
    parser.add_argument("--tracked-worktree", required=True, choices=("clean", "modified"))
    args = parser.parse_args()
    commit, pr_head = os.environ["RTI02_COMMIT_SHA"], os.environ["RTI02_PR_HEAD_SHA"]

    files, problems = [], []
    for path in sorted(args.evidence_dir.iterdir()):
        if path.name == INDEX or path.is_symlink() or not path.is_file():
            continue
        content = path.read_bytes()
        # Files left by an earlier run, or written by the CI job before the harness, are listed
        # but not claimed for this run.
        produced = path.stat().st_mtime >= args.since
        item = {"file": path.name, "bytes": len(content), "sha256": hashlib.sha256(content).hexdigest(),
                "produced_by_this_run": produced}
        if path.suffix == ".json" and produced:
            try:
                value = json.loads(content)
            except ValueError as exc:
                problems.append(f"{path.name} is not valid JSON: {exc}")
                value = None
            if isinstance(value, dict):
                item["suite_id"] = value.get("suite_id")
                for key, expected in (("commit_sha", commit), ("pr_head_sha", pr_head)):
                    if key in value and value[key] != expected:
                        problems.append(f"{path.name} names {key} {value[key]!r}")
        files.append(item)

    (args.evidence_dir / INDEX).write_text(json.dumps({
        "commit_sha": commit, "pr_head_sha": pr_head, "tracked_worktree": args.tracked_worktree,
        "github_actions_run_id": os.environ.get("GITHUB_RUN_ID", "local"),
        "github_actions_run_attempt": os.environ.get("GITHUB_RUN_ATTEMPT", "local"),
        "problems": problems, "files": files,
    }, indent=2) + "\n", encoding="utf-8")
    for problem in problems:
        print(f"Evidence index: {problem}", file=sys.stderr)
    return 1 if problems else 0


if __name__ == "__main__":
    raise SystemExit(main())
