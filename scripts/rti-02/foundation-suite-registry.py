#!/usr/bin/env python3
"""Fail-closed evaluator for the mandatory Foundation, CA-03/CA-04 and CA-09 suite evidence."""
from __future__ import annotations

import argparse
import json
import os
import sys
from pathlib import Path
from typing import Any

FOUNDATION_SUITES = ("FND-01", "FND-02", "FND-03", "FND-04")
CA34_SUITES = (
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
)
OUTBOX_PRODUCER_SUITES = ("OUTBOX-01", "OUTBOX-08")
OUTBOX_DELIVERY_SUITES = tuple(f"OUTBOX-{i:02d}" for i in range(2, 8))
OUTBOX_SUITES = OUTBOX_PRODUCER_SUITES + OUTBOX_DELIVERY_SUITES
CA09_SUITES = (
    "CA09-PRODUCER",
    "CA09-DELIVERY",
    "CA09-INBOX",
    "CA09-SECURITY",
    "CA09-WORKER",
    "CA09-CONCURRENCY",
    "CA09-EDGE",
)
# Contract section 11. T16 is this registry's own contract test (FND-04) and T17 is the
# CA34 and Foundation regression set, so neither is claimed by a CA09 suite.
CA09_TEST_IDS = tuple(f"CA09-T{i:02d}" for i in range(1, 16))
GOTRUE_SUITES = tuple(f"GOTRUE-{i:02d}" for i in range(1, 11))
RLS_SUITES = tuple(f"RLS-T{i:02d}" for i in range(1, 5))
FINAL_SUITES = OUTBOX_SUITES + GOTRUE_SUITES + RLS_SUITES
MANDATORY_SUITES = FOUNDATION_SUITES + CA34_SUITES + CA09_SUITES + GOTRUE_SUITES + OUTBOX_SUITES
# Still executed and recorded. They do not decide this gate.
DEFERRED_SUITES = RLS_SUITES
REQUIRED_SUITES = MANDATORY_SUITES + DEFERRED_SUITES
# Owned by PR #361 and not executed here.
NOT_APPLICABLE_SUITES = ("CRLS-BASELINE",) + tuple(f"CRLS-{i:02d}" for i in range(1, 13))
SUITE_OWNERSHIP = {
    **{suite_id: {"owner": "PR #360", "gate": "mandatory", "workstream": "CA-02 Foundation"}
       for suite_id in FOUNDATION_SUITES},
    **{suite_id: {"owner": "PR #360", "gate": "mandatory", "workstream": "CA-03/CA-04"}
       for suite_id in CA34_SUITES},
    **{suite_id: {"owner": "PR #360", "gate": "mandatory", "workstream": "GoTrue local integration"}
       for suite_id in GOTRUE_SUITES},
    **{suite_id: {"owner": "PR #360", "gate": "mandatory", "workstream": "Outbox producer"}
       for suite_id in OUTBOX_PRODUCER_SUITES},
    **{suite_id: {"owner": "CA-09", "gate": "mandatory", "workstream": "Outbox delivery and consumer"}
       for suite_id in OUTBOX_DELIVERY_SUITES},
    **{suite_id: {"owner": "CA-09", "gate": "mandatory", "workstream": "In-app notification delivery"}
       for suite_id in CA09_SUITES},
    **{suite_id: {"owner": "PR #361", "gate": "deferred", "workstream": "Critical RLS target state"}
       for suite_id in RLS_SUITES},
}
ALLOWED_STATUSES = {"Pass", "Partial", "Not Run", "Fail", "Blocked"}
GATE_DISPOSITIONS = ("pass", "deferred", "required-but-not-run", "failed", "not-applicable")
CA34_REQUIRED_FIELDS = (
    "suite_id", "status", "commit_sha", "runtime", "started_at", "finished_at",
    "planned", "executed", "passed", "failed", "tests", "covered_test_ids", "evidence_log",
)


class RegistryError(ValueError):
    pass


def ca34_artifact_problems(path: Path, suite_id: str, declared_status: str) -> list[str]:
    """Validate the machine-readable CA34 suite artifact; return the problems found."""
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        return [f"artifact is not valid JSON: {exc}"]
    if not isinstance(value, dict):
        return ["artifact is not a JSON object"]
    problems = [f"missing field {k}" for k in CA34_REQUIRED_FIELDS if k not in value]
    if problems:
        return problems
    if value["suite_id"] != suite_id:
        problems.append(f"artifact suite_id {value['suite_id']!r} does not match {suite_id}")
    if value["status"] != declared_status:
        problems.append(f"artifact status {value['status']!r} does not match declared {declared_status!r}")
    if not value["commit_sha"]:
        problems.append("commit_sha is empty")
    runtime = value["runtime"] if isinstance(value["runtime"], dict) else {}
    if not runtime.get("postgres_server_version"):
        problems.append("runtime postgres_server_version is empty")
    counts = [value[k] for k in ("planned", "executed", "passed", "failed")]
    if not all(isinstance(c, int) and c >= 0 for c in counts):
        problems.append("counts must be non-negative integers")
        return problems
    tests = value["tests"]
    if not isinstance(tests, list) or len(tests) != value["executed"]:
        problems.append("tests list does not match executed count")
    if value["passed"] + value["failed"] != value["executed"]:
        problems.append("passed + failed does not equal executed")
    if declared_status == "Pass":
        if value["executed"] == 0 or value["executed"] != value["planned"]:
            problems.append("Pass requires executed == planned > 0")
        if value["failed"] != 0 or not all(isinstance(t, dict) and t.get("ok") is True for t in tests or []):
            problems.append("Pass requires every executed test to pass")
        if not value["covered_test_ids"]:
            problems.append("Pass requires covered test IDs")
    return problems


def ca09_artifact_problems(path: Path, suite_id: str, declared_status: str) -> list[str]:
    """CA34 artifact rules plus the current commit and a retained, non-empty log."""
    problems = ca34_artifact_problems(path, suite_id, declared_status)
    if problems:
        return problems
    return run_evidence_problems(path, json.loads(path.read_text(encoding="utf-8")))


def run_evidence_problems(path: Path, value: dict[str, Any]) -> list[str]:
    problems = []
    expected = os.environ.get("RTI02_COMMIT_SHA")
    if expected and value["commit_sha"] != expected:
        problems.append("commit_sha does not match the current run")
    log = value["evidence_log"]
    if not isinstance(log, str) or not log or Path(log).name != log:
        problems.append("evidence_log must be a safe filename")
    else:
        log_path = path.parent / log
        if log_path.is_symlink() or not log_path.is_file() or log_path.stat().st_size == 0:
            problems.append("evidence log is missing, empty, or unsafe")
    return problems


def final_artifact_problems(path: Path, suite_id: str, declared_status: str) -> list[str]:
    problems = ca34_artifact_problems(path, suite_id, declared_status)
    if problems:
        return problems
    value = json.loads(path.read_text(encoding="utf-8"))
    problems = run_evidence_problems(path, value)
    tests = value["tests"]
    if not isinstance(tests, list) or len(tests) != 1 or not isinstance(tests[0], dict):
        return problems + ["final verification artifact must contain exactly one test"]
    test = tests[0]
    if test.get("id") != suite_id or test.get("status") != declared_status:
        problems.append("test ID or test status does not match the suite")
    for key in ("user_context", "error_code", "final_db_state"):
        if key not in test:
            problems.append(f"test is missing {key}")
    if not test.get("user_context"):
        problems.append("user_context is empty")
    if test.get("final_db_state") is None:
        problems.append("final_db_state is missing")
    if declared_status == "Pass":
        assertions = test.get("assertions")
        if not isinstance(assertions, list) or not assertions or not all(
                isinstance(a, dict) and a.get("ok") is True for a in assertions):
            problems.append("Pass requires executed assertions and every assertion to pass")
        if suite_id not in value["covered_test_ids"]:
            problems.append("Pass does not cover its suite ID")
    if declared_status == "Blocked" and not test.get("reason"):
        problems.append("Blocked requires a recorded reason")
    return problems


def evaluate(payload: dict[str, Any], evidence_dir: Path) -> dict[str, Any]:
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
        if suite_id in NOT_APPLICABLE_SUITES:
            raise RegistryError(f"{suite_id} is not applicable to this gate")
        if suite_id not in REQUIRED_SUITES:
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

    missing = [suite_id for suite_id in REQUIRED_SUITES if suite_id not in by_id]
    if missing:
        raise RegistryError("missing mandatory suites: " + ", ".join(missing))

    evidence_root = evidence_dir.resolve()
    evaluated = []
    ca09_covered: set[str] = set()
    for suite_id in REQUIRED_SUITES:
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
        problems: list[str] = []
        validator = (ca34_artifact_problems if suite_id in CA34_SUITES
                     else ca09_artifact_problems if suite_id in CA09_SUITES
                     else final_artifact_problems if suite_id in FINAL_SUITES else None)
        if validator:
            problems = (validator(artifact_path, suite_id, suite["status"])
                        if artifact_present else ["evidence artifact is missing, empty, or unsafe"])
            if suite["status"] == "Pass" and problems:
                raise RegistryError(f"{suite_id} is Pass but its evidence is inconsistent: {'; '.join(problems)}")
        # Missing or invalid evidence can never count as anything but Fail.
        effective = suite["status"] if artifact_present and not problems else "Fail"
        if suite_id in CA09_SUITES and effective == "Pass":
            ca09_covered.update(json.loads(artifact_path.read_text(encoding="utf-8"))["covered_test_ids"])
        ownership = SUITE_OWNERSHIP[suite_id]
        if ownership["gate"] == "deferred":
            if effective == "Pass":
                raise RegistryError(f"{suite_id} is deferred and cannot be Pass")
            disposition = "deferred" if effective == "Blocked" else (
                "required-but-not-run" if effective == "Not Run" else "failed")
        elif effective == "Pass":
            disposition = "pass"
        elif effective == "Not Run":
            disposition = "required-but-not-run"
        else:
            disposition = "failed"
        evaluated.append({**suite, **ownership, "evidence_present": artifact_present,
                          "effective_status": effective, "gate_disposition": disposition,
                          "evidence_problems": problems})

    def group(ids: tuple[str, ...]) -> str:
        items = [s for s in evaluated if s["suite_id"] in ids]
        return "Pass" if items and all(s["effective_status"] == "Pass" for s in items) else "Blocked"

    ca09_uncovered = [test_id for test_id in CA09_TEST_IDS if test_id not in ca09_covered]
    foundation = group(FOUNDATION_SUITES)
    ca34 = group(CA34_SUITES)
    ca09 = "Pass" if group(CA09_SUITES) == "Pass" and not ca09_uncovered else "Blocked"
    outbox_producer = group(OUTBOX_PRODUCER_SUITES)
    outbox_delivery = group(OUTBOX_DELIVERY_SUITES)
    gotrue = group(GOTRUE_SUITES)
    mandatory_pass = all(
        s["gate_disposition"] == "pass" for s in evaluated if s["gate"] == "mandatory")
    deferred_visible = all(
        s["gate_disposition"] == "deferred" for s in evaluated if s["gate"] == "deferred")
    unexpected = [
        s["suite_id"] for s in evaluated
        if s["gate"] == "mandatory" and s["gate_disposition"] != "pass"
    ] + [
        s["suite_id"] for s in evaluated
        if s["gate"] == "deferred" and s["gate_disposition"] != "deferred"
    ]
    return {
        "registry_version": 6,
        "gate": "CA-09",
        "foundation_overall": foundation,
        "ca34_overall": ca34,
        "ca09_overall": ca09,
        "ca09_uncovered_test_ids": ca09_uncovered,
        "outbox_producer_overall": outbox_producer,
        "gotrue_overall": gotrue,
        "outbox_delivery_overall": outbox_delivery,
        "critical_rls_overall": "Deferred",
        "ca02_final_closure": "Open",
        "overall_status": "Pass" if mandatory_pass and deferred_visible and not ca09_uncovered else "Blocked",
        "blocked_suites": [s["suite_id"] for s in evaluated if s["effective_status"] == "Blocked"],
        "deferred_suites": [s["suite_id"] for s in evaluated if s["gate_disposition"] == "deferred"],
        "not_applicable_suites": list(NOT_APPLICABLE_SUITES),
        "unexpected_failure_suites": unexpected,
        "mandatory_suites": evaluated,
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--input", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--evidence-dir", required=True, type=Path)
    args = parser.parse_args()
    try:
        payload = json.loads(args.input.read_text(encoding="utf-8"))
        if not isinstance(payload, dict):
            raise RegistryError("registry input must be a JSON object")
        result = evaluate(payload, args.evidence_dir)
        args.output.write_text(json.dumps(result, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    except (OSError, json.JSONDecodeError, RegistryError) as exc:
        print(f"Mandatory suite registry error: {exc}", file=sys.stderr)
        return 2
    if result["overall_status"] != "Pass":
        print("Mandatory suite registry is incomplete; refusing a green result.", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
