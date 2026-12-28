#!/usr/bin/env python3
"""Fail-closed evaluator for PR #361 mandatory suite evidence.

This branch owns only FND-01..04, CRLS-BASELINE and CRLS-01..12.
Suites owned by PR #360 or deferred to CA-09 stay visible and are never Pass here.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any

GATE_ID = "pr-361-critical-rls-disposable"
PR_NUMBER = 361
FOUNDATION_SUITES = ("FND-01", "FND-02", "FND-03", "FND-04")
CRITICAL_RLS_SUITES = ("CRLS-BASELINE",) + tuple(f"CRLS-{i:02d}" for i in range(1, 13))
REQUIRED_SUITES = FOUNDATION_SUITES + CRITICAL_RLS_SUITES

# Owned by PR #360. Not applicable to this PR's mandatory gate.
PR360_SUITES = (
    "CA34-SCHEMA",
    "CA34-IDENTITY",
    "CA34-PRIVILEGE",
    "CA34-INVITATION",
    "CA34-ACCEPTANCE",
    "CA34-MAPPING",
    "CA34-BLOCK",
    "CA34-IDEMPOTENCY",
    "CA34-ATOMICITY",
    "CA34-CONCURRENCY",
    "GOTRUE-01",
    "GOTRUE-02",
    "GOTRUE-03",
    "GOTRUE-04",
    "GOTRUE-05",
    "GOTRUE-06",
    "GOTRUE-07",
    "GOTRUE-08",
    "GOTRUE-09",
    "GOTRUE-10",
    "OUTBOX-01",
    "OUTBOX-08",
)
# Deferred to CA-09. Do not add these as executable suites on this branch.
CA09_SUITES = tuple(f"OUTBOX-{i:02d}" for i in range(2, 8))

ALLOWED_MANDATORY_STATUSES = {"Pass", "Partial", "Not Run", "Fail", "Blocked"}
ALLOWED_NON_MANDATORY_STATUSES = {"Not Applicable", "Deferred"}
STATUS_DEFINITIONS = {
    "Pass": "Mandatory suite executed and every assertion held, with retained evidence.",
    "Fail": "Mandatory suite executed and at least one assertion failed.",
    "Not Run": "Mandatory suite was required but was not executed. Not Pass.",
    "Blocked": "Mandatory suite could not complete because a prerequisite failed. Not Pass.",
    "Partial": "Mandatory suite ran incompletely. Not Pass.",
    "Not Applicable": "Suite is owned by another PR and is outside this PR's mandatory gate.",
    "Deferred": "Suite is deferred to another workstream and is not executed here.",
    "Skipped": "Invalid. A skipped mandatory suite is not Pass.",
}


class RegistryError(ValueError):
    pass


def suite_ownership() -> dict[str, dict[str, str]]:
    owned: dict[str, dict[str, str]] = {}
    for suite_id in FOUNDATION_SUITES:
        owned[suite_id] = {
            "owner": "pr-361",
            "gate": "mandatory",
            "applicability": "required",
        }
    for suite_id in CRITICAL_RLS_SUITES:
        owned[suite_id] = {
            "owner": "pr-361",
            "gate": "mandatory",
            "applicability": "required",
        }
    for suite_id in PR360_SUITES:
        owned[suite_id] = {
            "owner": "pr-360",
            "gate": "not-applicable-to-pr-361",
            "applicability": "not_applicable",
        }
    for suite_id in CA09_SUITES:
        owned[suite_id] = {
            "owner": "ca-09",
            "gate": "deferred",
            "applicability": "deferred",
        }
    return owned


def default_non_mandatory_entries() -> list[dict[str, str]]:
    entries = []
    for suite_id in PR360_SUITES:
        entries.append(
            {
                "suite_id": suite_id,
                "status": "Not Applicable",
                "owner": "pr-360",
                "reason": "Owned by PR #360; not part of the PR #361 mandatory gate.",
            }
        )
    for suite_id in CA09_SUITES:
        entries.append(
            {
                "suite_id": suite_id,
                "status": "Deferred",
                "owner": "ca-09",
                "reason": "Deferred to CA-09; not executed on this branch.",
            }
        )
    return entries


def _validate_non_mandatory(raw: Any) -> list[dict[str, Any]]:
    expected = {item["suite_id"]: item for item in default_non_mandatory_entries()}
    if raw is None:
        return list(expected.values())
    if not isinstance(raw, list):
        raise RegistryError("non_mandatory_suites must be an array")
    seen: dict[str, dict[str, Any]] = {}
    for item in raw:
        if not isinstance(item, dict):
            raise RegistryError("each non-mandatory suite entry must be an object")
        suite_id = item.get("suite_id")
        if suite_id not in expected:
            raise RegistryError(f"unknown non-mandatory suite: {suite_id}")
        if suite_id in seen:
            raise RegistryError(f"duplicate non-mandatory suite: {suite_id}")
        status = item.get("status")
        if status == "Pass":
            raise RegistryError(f"{suite_id} is not mandatory on PR #361 and must never be Pass")
        if status not in ALLOWED_NON_MANDATORY_STATUSES:
            raise RegistryError(f"invalid non-mandatory status for {suite_id}: {status!r}")
        expected_status = expected[suite_id]["status"]
        if status != expected_status:
            raise RegistryError(
                f"{suite_id} must be recorded as {expected_status}, not {status}"
            )
        seen[suite_id] = {
            "suite_id": suite_id,
            "status": status,
            "owner": expected[suite_id]["owner"],
            "reason": item.get("reason") or expected[suite_id]["reason"],
        }
    missing = [suite_id for suite_id in expected if suite_id not in seen]
    if missing:
        raise RegistryError("missing visible deferred/not-applicable suites: " + ", ".join(missing))
    return [seen[suite_id] for suite_id in expected]


def evaluate(
    payload: dict[str, Any],
    evidence_dir: Path,
    required_suites: tuple[str, ...] = REQUIRED_SUITES,
) -> dict[str, Any]:
    raw = payload.get("mandatory_suites")
    if not isinstance(raw, list):
        raise RegistryError("mandatory_suites must be an array")

    gate = payload.get("gate", GATE_ID)
    if gate != GATE_ID and required_suites == REQUIRED_SUITES:
        raise RegistryError(f"unexpected gate metadata: {gate!r}")

    by_id: dict[str, dict[str, Any]] = {}
    ownership = suite_ownership()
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
        if status == "Skipped":
            raise RegistryError(f"invalid status for {suite_id}: {status!r}")
        if not isinstance(status, str) or status not in ALLOWED_MANDATORY_STATUSES:
            raise RegistryError(f"invalid status for {suite_id}: {status!r}")
        artifact = item.get("evidence_artifact")
        if not isinstance(artifact, str) or not artifact or Path(artifact).name != artifact:
            raise RegistryError(f"{suite_id} must declare a safe evidence_artifact filename")
        by_id[suite_id] = {
            "suite_id": suite_id,
            "status": status,
            "evidence_artifact": artifact,
            "owner": ownership[suite_id]["owner"],
            "gate": ownership[suite_id]["gate"],
            "applicability": ownership[suite_id]["applicability"],
        }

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
            raise RegistryError(
                f"{suite_id} is Pass but evidence artifact is missing, empty, or unsafe: {artifact_path.name}"
            )
        evaluated.append({**suite, "evidence_present": artifact_present})

    non_mandatory = []
    if required_suites == REQUIRED_SUITES:
        non_mandatory = _validate_non_mandatory(payload.get("non_mandatory_suites"))

    overall = "Pass" if all(item["status"] == "Pass" and item["evidence_present"] for item in evaluated) else "Blocked"
    return {
        "registry_version": 3,
        "gate": GATE_ID,
        "pr": PR_NUMBER,
        "overall_status": overall,
        "mandatory_suites": evaluated,
        "non_mandatory_suites": non_mandatory,
        "status_definitions": STATUS_DEFINITIONS,
        "fails_only_for_mandatory_set": True,
        "ca02_final_closure": "Open",
        "hosted_production_remediation": "Blocked",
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
        print("PR #361 mandatory suite registry is incomplete; refusing a green result.", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
