#!/usr/bin/env python3
"""Fail-closed evaluator for every RTI-02 suite: Foundation, CA34, CA09, outbox, GoTrue and Critical RLS.

SUITES is the single source of suite ownership. Callers must repeat the owner, gate family and
requirement of each suite they submit, and the contract tests pin the same table, so an ownership
change fails until all three agree.
"""
from __future__ import annotations

import argparse
import json
import os
import re
import sys
from pathlib import Path
from typing import Any, Callable, NamedTuple

REGISTRY_VERSION = 7
GATE = "RTI-02"
REQUIREMENTS = ("mandatory", "deferred", "not-applicable")


class Suite(NamedTuple):
    suite_id: str
    gate_family: str
    owner: str
    workstream: str
    requirement: str


def family(ids: tuple[str, ...], gate_family: str, owner: str, workstream: str,
           requirement: str = "mandatory") -> tuple[Suite, ...]:
    return tuple(Suite(i, gate_family, owner, workstream, requirement) for i in ids)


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
OUTBOX_PRODUCER_SUITES = ("OUTBOX-01", "OUTBOX-08")
OUTBOX_DELIVERY_SUITES = tuple(f"OUTBOX-{i:02d}" for i in range(2, 8))
OUTBOX_SUITES = OUTBOX_PRODUCER_SUITES + OUTBOX_DELIVERY_SUITES
GOTRUE_SUITES = tuple(f"GOTRUE-{i:02d}" for i in range(1, 11))
RLS_SUITES = tuple(f"RLS-T{i:02d}" for i in range(1, 5))
CRITICAL_RLS_SUITES = ("CRLS-BASELINE",) + tuple(f"CRLS-{i:02d}" for i in range(1, 13))
FINAL_SUITES = OUTBOX_SUITES + GOTRUE_SUITES + RLS_SUITES

# Listed in execution order.
SUITES: tuple[Suite, ...] = (
    family(FOUNDATION_SUITES, "foundation", "PR #360", "CA-02 Foundation")
    + family(CA34_SUITES, "coach-athlete", "PR #360", "CA-03/CA-04")
    + family(CA09_SUITES, "ca-09", "CA-09", "In-app notification delivery")
    + family(OUTBOX_PRODUCER_SUITES, "outbox-producer", "PR #360", "Outbox producer")
    + family(OUTBOX_DELIVERY_SUITES, "outbox-delivery", "CA-09", "Outbox delivery and consumer")
    + family(GOTRUE_SUITES, "gotrue", "PR #360", "GoTrue local integration")
    # Still executed and recorded. They need external confirmation and do not decide this gate.
    + family(RLS_SUITES, "critical-rls-rollout", "PR #361", "Critical RLS target state", "deferred")
    + family(CRITICAL_RLS_SUITES, "critical-rls", "PR #361", "Critical RLS disposable target state")
)
MANDATORY_SUITES = tuple(s.suite_id for s in SUITES if s.requirement == "mandatory")
DEFERRED_SUITES = tuple(s.suite_id for s in SUITES if s.requirement == "deferred")
NOT_APPLICABLE_SUITES = tuple(s.suite_id for s in SUITES if s.requirement == "not-applicable")
REQUIRED_SUITES = tuple(s.suite_id for s in SUITES if s.requirement != "not-applicable")

ALLOWED_STATUSES = {"Pass", "Partial", "Not Run", "Fail", "Blocked"}
GATE_DISPOSITIONS = ("pass", "deferred", "required-but-not-run", "failed", "not-applicable")
ARTIFACT_REQUIRED_FIELDS = (
    "suite_id", "status", "commit_sha", "runtime", "started_at", "finished_at",
    "planned", "executed", "passed", "failed", "tests", "covered_test_ids", "evidence_log",
)
SHA = re.compile(r"^[0-9a-f]{40}$")
NOT_EXECUTED = re.compile(r"(?:^|\s)#\s*(?:SKIP|TODO)\b", re.IGNORECASE)
NOT_EXECUTED_STATUSES = {"skip", "skipped", "todo", "not run", "blocked"}


class RegistryError(ValueError):
    pass


class RunIdentity(NamedTuple):
    commit_sha: str
    pr_head_sha: str


def run_identity() -> RunIdentity:
    identity = RunIdentity(os.environ.get("RTI02_COMMIT_SHA", ""), os.environ.get("RTI02_PR_HEAD_SHA", ""))
    for name, value in (("RTI02_COMMIT_SHA", identity.commit_sha), ("RTI02_PR_HEAD_SHA", identity.pr_head_sha)):
        if not SHA.match(value):
            raise RegistryError(f"{name} must be the full SHA of the current run")
    return identity


def identity_problems(value: dict[str, Any], suite_id: str, run: RunIdentity) -> list[str]:
    problems = []
    if value.get("suite_id") != suite_id:
        problems.append(f"artifact suite_id {value.get('suite_id')!r} does not match {suite_id}")
    if value.get("commit_sha") != run.commit_sha:
        problems.append("commit_sha does not match the current run")
    if value.get("pr_head_sha") != run.pr_head_sha:
        problems.append("pr_head_sha does not match the current run")
    return problems


def log_problems(path: Path, value: dict[str, Any]) -> list[str]:
    log = value.get("evidence_log")
    if not isinstance(log, str) or not log or Path(log).name != log:
        return ["evidence_log must be a safe filename"]
    log_path = path.parent / log
    if log_path.is_symlink() or not log_path.is_file() or log_path.stat().st_size == 0:
        return ["evidence log is missing, empty, or unsafe"]
    return []


def not_executed(test: Any) -> bool:
    """True for a skipped or TODO test, or for a test that contains one."""
    if not isinstance(test, dict):
        return False
    return bool(
        test.get("skipped") or test.get("todo")
        or str(test.get("status", "")).lower() in NOT_EXECUTED_STATUSES
        or NOT_EXECUTED.search(str(test.get("description", "")))
        or any(not_executed(x) for key in ("assertions", "checks") for x in test.get(key) or [])
    )


def execution_problems(value: dict[str, Any], declared_status: str) -> list[str]:
    counts = [value.get(k) for k in ("planned", "executed", "passed", "failed")]
    if not all(type(c) is int and c >= 0 for c in counts):
        return ["counts must be non-negative integers"]
    problems = []
    tests = value.get("tests")
    if not isinstance(tests, list) or len(tests) != value["executed"]:
        problems.append("tests list does not match executed count")
        tests = []
    if value["passed"] + value["failed"] != value["executed"]:
        problems.append("passed + failed does not equal executed")
    if declared_status == "Pass":
        if value["executed"] == 0 or value["executed"] != value["planned"]:
            problems.append("Pass requires executed == planned > 0")
        if value["failed"] != 0 or not all(isinstance(t, dict) and t.get("ok") is True for t in tests):
            problems.append("Pass requires every executed test to pass")
        if value.get("skipped") or any(not_executed(t) for t in tests):
            problems.append("Pass cannot contain skipped or TODO tests")
    return problems


def foundation_problems(path: Path, value: dict[str, Any], suite_id: str, declared_status: str) -> list[str]:
    # FND-01 evidence is the runtime manifest, captured before the suite is evaluated: it has no
    # status or log of its own.
    if suite_id == "FND-01":
        return []
    problems = log_problems(path, value)
    if value.get("status") != declared_status:
        problems.append(f"artifact status {value.get('status')!r} does not match declared {declared_status!r}")
    if suite_id == "FND-04":
        problems += execution_problems(value, declared_status)
    return problems


def suite_problems(path: Path, value: dict[str, Any], suite_id: str, declared_status: str) -> list[str]:
    problems = [f"missing field {k}" for k in ARTIFACT_REQUIRED_FIELDS if k not in value]
    if problems:
        return problems
    if value["status"] != declared_status:
        problems.append(f"artifact status {value['status']!r} does not match declared {declared_status!r}")
    runtime = value["runtime"] if isinstance(value["runtime"], dict) else {}
    if not runtime.get("postgres_server_version"):
        problems.append("runtime postgres_server_version is empty")
    problems += execution_problems(value, declared_status)
    if declared_status == "Pass" and not value["covered_test_ids"]:
        problems.append("Pass requires covered test IDs")
    return problems + log_problems(path, value)


def critical_rls_problems(path: Path, value: dict[str, Any], suite_id: str, declared_status: str) -> list[str]:
    problems = suite_problems(path, value, suite_id, declared_status)
    if not problems and declared_status == "Pass":
        if value.get("error"):
            problems.append("Pass cannot carry an error")
        if value["covered_test_ids"] != [suite_id]:
            problems.append("Pass must cover exactly its suite ID")
    return problems


def final_problems(path: Path, value: dict[str, Any], suite_id: str, declared_status: str) -> list[str]:
    problems = suite_problems(path, value, suite_id, declared_status)
    if any(p.startswith("missing field") for p in problems):
        return problems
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


VALIDATORS: dict[str, Callable[[Path, dict[str, Any], str, str], list[str]]] = {
    "foundation": foundation_problems,
    "coach-athlete": suite_problems,
    "ca-09": suite_problems,
    "outbox-producer": final_problems,
    "outbox-delivery": final_problems,
    "gotrue": final_problems,
    "critical-rls-rollout": final_problems,
    "critical-rls": critical_rls_problems,
}


def load_artifact(path: Path) -> tuple[dict[str, Any], list[str]]:
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as exc:
        return {}, [f"artifact is not valid JSON: {exc}"]
    if not isinstance(value, dict):
        return {}, ["artifact is not a JSON object"]
    return value, []


def read_entries(raw: Any, suites: tuple[Suite, ...]) -> dict[str, dict[str, Any]]:
    """Validates the submitted suite records against the registry and returns them by suite ID."""
    if not isinstance(raw, list):
        raise RegistryError("mandatory_suites must be an array")
    known = {s.suite_id: s for s in suites}
    by_id: dict[str, dict[str, Any]] = {}
    artifacts: dict[str, str] = {}
    for item in raw:
        if not isinstance(item, dict):
            raise RegistryError("each suite entry must be an object")
        suite_id = item.get("suite_id")
        if not isinstance(suite_id, str) or not suite_id:
            raise RegistryError("suite_id must be a non-empty string")
        suite = known.get(suite_id)
        if suite is None:
            raise RegistryError(f"unknown mandatory suite: {suite_id}")
        if suite.requirement == "not-applicable":
            raise RegistryError(f"{suite_id} is not applicable to this gate")
        if suite_id in by_id:
            raise RegistryError(f"duplicate mandatory suite: {suite_id}")
        for field in ("owner", "gate_family", "requirement"):
            if item.get(field) != getattr(suite, field):
                raise RegistryError(
                    f"{suite_id} {field} is {item.get(field)!r}, registry has {getattr(suite, field)!r}")
        status = item.get("status")
        if not isinstance(status, str) or status not in ALLOWED_STATUSES:
            raise RegistryError(f"invalid status for {suite_id}: {status!r}")
        artifact = item.get("evidence_artifact")
        if not isinstance(artifact, str) or not artifact or Path(artifact).name != artifact:
            raise RegistryError(f"{suite_id} must declare a safe evidence_artifact filename")
        if artifact in artifacts:
            raise RegistryError(f"{suite_id} and {artifacts[artifact]} declare the same evidence_artifact")
        artifacts[artifact] = suite_id
        by_id[suite_id] = {"suite_id": suite_id, "status": status, "evidence_artifact": artifact}

    missing = [s.suite_id for s in suites if s.requirement != "not-applicable" and s.suite_id not in by_id]
    if missing:
        raise RegistryError("missing mandatory suites: " + ", ".join(missing))
    return by_id


def check_registry(suites: tuple[Suite, ...]) -> None:
    ids = [s.suite_id for s in suites]
    if len(ids) != len(set(ids)):
        raise RegistryError("registry defines a suite ID more than once")
    for suite in suites:
        if suite.requirement not in REQUIREMENTS:
            raise RegistryError(f"{suite.suite_id} has an invalid requirement: {suite.requirement!r}")
        if not suite.owner or not suite.workstream or suite.gate_family not in VALIDATORS:
            raise RegistryError(f"{suite.suite_id} needs an owner, a workstream and a known gate family")


def evaluate_suite(suite: Suite, entry: dict[str, Any], evidence_dir: Path, run: RunIdentity) -> dict[str, Any]:
    suite_id, status = suite.suite_id, entry["status"]
    path = evidence_dir / entry["evidence_artifact"]
    present = (
        not path.is_symlink()
        and path.is_file()
        and path.resolve().parent == evidence_dir.resolve()
        and path.stat().st_size > 0
    )
    if status == "Pass" and not present:
        raise RegistryError(f"{suite_id} is Pass but evidence artifact is missing, empty, or unsafe: {path.name}")
    value: dict[str, Any] = {}
    problems = ["evidence artifact is missing, empty, or unsafe"]
    if present:
        value, problems = load_artifact(path)
        if not problems:
            problems = (identity_problems(value, suite_id, run)
                        + VALIDATORS[suite.gate_family](path, value, suite_id, status))
    if status == "Pass" and problems:
        raise RegistryError(f"{suite_id} is Pass but its evidence is inconsistent: {'; '.join(problems)}")
    # Missing or invalid evidence can never count as anything but Fail.
    effective = "Fail" if problems else status
    if suite.requirement == "deferred":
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
    return {
        **entry, "owner": suite.owner, "gate_family": suite.gate_family, "workstream": suite.workstream,
        "requirement": suite.requirement, "evidence_present": present, "effective_status": effective,
        "gate_disposition": disposition, "evidence_problems": problems,
        "covered_test_ids": value.get("covered_test_ids", []) if effective == "Pass" else [],
    }


def evaluate(payload: dict[str, Any], evidence_dir: Path, scope: str = "all",
             suites: tuple[Suite, ...] = SUITES) -> dict[str, Any]:
    if scope == "foundation":
        suites = tuple(s for s in suites if s.gate_family == "foundation")
    elif scope != "all":
        raise RegistryError(f"unknown scope: {scope!r}")
    check_registry(suites)
    run = run_identity()
    if (payload.get("commit_sha"), payload.get("pr_head_sha")) != run:
        raise RegistryError("registry input does not belong to the current run")
    by_id = read_entries(payload.get("mandatory_suites"), suites)
    evaluated = [evaluate_suite(s, by_id[s.suite_id], evidence_dir, run)
                 for s in suites if s.requirement != "not-applicable"]

    def group(gate_family: str) -> str:
        items = [s for s in evaluated if s["gate_family"] == gate_family]
        if not items:
            return "Not Evaluated"
        if all(s["gate_disposition"] == "deferred" for s in items):
            return "Deferred"
        return "Pass" if all(s["effective_status"] == "Pass" for s in items) else "Blocked"

    ca09_covered = {t for s in evaluated if s["gate_family"] == "ca-09" for t in s["covered_test_ids"]}
    ca09_uncovered = [t for t in CA09_TEST_IDS if t not in ca09_covered] if scope == "all" else []
    unexpected = [s["suite_id"] for s in evaluated
                  if s["gate_disposition"] != ("deferred" if s["requirement"] == "deferred" else "pass")]
    return {
        "registry_version": REGISTRY_VERSION,
        "gate": GATE,
        "scope": scope,
        "commit_sha": run.commit_sha,
        "pr_head_sha": run.pr_head_sha,
        "foundation_overall": group("foundation"),
        "ca34_overall": group("coach-athlete"),
        "ca09_overall": "Blocked" if ca09_uncovered else group("ca-09"),
        "ca09_uncovered_test_ids": ca09_uncovered,
        "outbox_producer_overall": group("outbox-producer"),
        "outbox_delivery_overall": group("outbox-delivery"),
        "gotrue_overall": group("gotrue"),
        "critical_rls_overall": group("critical-rls"),
        "critical_rls_rollout_overall": group("critical-rls-rollout"),
        "critical_rls_production_remediation": "Blocked",
        "ca02_final_closure": "Open",
        "overall_status": "Pass" if evaluated and not unexpected and not ca09_uncovered else "Blocked",
        "blocked_suites": [s["suite_id"] for s in evaluated if s["effective_status"] == "Blocked"],
        "deferred_suites": [s["suite_id"] for s in evaluated if s["gate_disposition"] == "deferred"],
        "not_applicable_suites": [s.suite_id for s in suites if s.requirement == "not-applicable"],
        "unexpected_failure_suites": unexpected,
        "mandatory_suites": evaluated,
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--input", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--evidence-dir", required=True, type=Path)
    parser.add_argument("--scope", choices=("all", "foundation"), default="all")
    args = parser.parse_args()
    try:
        # A rejected input must not leave the result of an earlier run behind.
        args.output.unlink(missing_ok=True)
        payload = json.loads(args.input.read_text(encoding="utf-8"))
        if not isinstance(payload, dict):
            raise RegistryError("registry input must be a JSON object")
        result = evaluate(payload, args.evidence_dir, args.scope)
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
