#!/usr/bin/env python3
"""Fail-closed evaluator for mandatory CA-02 Foundation and Critical RLS suite evidence."""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any

FOUNDATION_SUITES = ("FND-01", "FND-02", "FND-03", "FND-04")
CRITICAL_RLS_SUITES = ("CRLS-BASELINE",) + tuple(f"CRLS-{i:02d}" for i in range(1, 13))
REQUIRED_SUITES = FOUNDATION_SUITES + CRITICAL_RLS_SUITES
ALLOWED_STATUSES = {"Pass", "Partial", "Not Run", "Fail", "Blocked"}


class RegistryError(ValueError):
    pass


def evaluate(payload: dict[str, Any], evidence_dir: Path, required_suites: tuple[str, ...] = REQUIRED_SUITES) -> dict[str, Any]:
    raw = payload.get("mandatory_suites")
    if not isinstance(raw, list):
        raise RegistryError("mandatory_suites must be an array")

    by_id: dict[str, dict[str, Any]] = {}
    for item in raw:
        if not isinstance(item, dict):
            raise RegistryError("each suite entry must be an object")
        suite_id = item.get("suite_id")
        if not isinstance(suite_id, str) or not suite_id:
            raise RegistryError("suite_id must be a non-empty string")
        if suite_id not in required_suites:
            raise RegistryError(f"unknown mandatory suite: {suite_id}")
        if suite_id in by_id:
            raise RegistryError(f"duplicate mandatory suite: {suite_id}")
        status = item.get("status")
        if not isinstance(status, str) or status not in ALLOWED_STATUSES:
            raise RegistryError(f"invalid status for {suite_id}: {status!r}")
        artifact = item.get("evidence_artifact")
        if not isinstance(artifact, str) or not artifact or Path(artifact).name != artifact:
            raise RegistryError(f"{suite_id} must declare a safe evidence_artifact filename")
        by_id[suite_id] = {"suite_id": suite_id, "status": status, "evidence_artifact": artifact}

    missing = [suite_id for suite_id in required_suites if suite_id not in by_id]
    if missing:
        raise RegistryError("missing mandatory suites: " + ", ".join(missing))

    evidence_root = evidence_dir.resolve()
    evaluated = []
    for suite_id in required_suites:
        suite = by_id[suite_id]
        artifact_path = evidence_dir / suite["evidence_artifact"]
        artifact_present = (
            not artifact_path.is_symlink()
            and artifact_path.is_file()
            and artifact_path.resolve().parent == evidence_root
            and artifact_path.stat().st_size > 0
        )
        if suite["status"] == "Pass" and not artifact_present:
            raise RegistryError(f"{suite_id} is Pass but evidence artifact is missing, empty, or unsafe: {artifact_path.name}")
        evaluated.append({**suite, "evidence_present": artifact_present})

    overall = "Pass" if all(item["status"] == "Pass" and item["evidence_present"] for item in evaluated) else "Blocked"
    return {
        "registry_version": 2,
        "overall_status": overall,
        "mandatory_suites": evaluated,
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--input", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--evidence-dir", required=True, type=Path)
    parser.add_argument("--scope", choices=("all", "foundation"), default="all")
    args = parser.parse_args()
    required = FOUNDATION_SUITES if args.scope == "foundation" else REQUIRED_SUITES
    try:
        payload = json.loads(args.input.read_text(encoding="utf-8"))
        if not isinstance(payload, dict):
            raise RegistryError("registry input must be a JSON object")
        result = evaluate(payload, args.evidence_dir, required)
        args.output.write_text(json.dumps(result, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    except (OSError, json.JSONDecodeError, RegistryError) as exc:
        print(f"Foundation suite registry error: {exc}", file=sys.stderr)
        return 2
    if result["overall_status"] != "Pass":
        print("CA-02 Foundation mandatory suite registry is incomplete; refusing a green result.", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
