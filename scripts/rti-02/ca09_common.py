"""Shared evidence writer and Edge Function client for the CA-09 suites."""
from __future__ import annotations

import hashlib
import json
import os
import urllib.error
import urllib.request
from pathlib import Path

from final_verification_common import OPENER, ROOT, Db, now, require_loopback, sanitize

WORKER_PATH = "/functions/v1/notification-worker"


def invoke_worker(api: str, token: str | None, method: str = "POST", timeout: float = 70):
    """Calls the deployed-form Edge Function on the disposable stack through the local gateway."""
    require_loopback(api)
    headers = {"Authorization": "Bearer " + token} if token else {}
    req = urllib.request.Request(api.rstrip("/") + WORKER_PATH, data=b"" if method == "POST" else None,
                                 headers=headers, method=method)
    try:
        with OPENER.open(req, timeout=timeout) as response:
            status, raw = response.status, response.read().decode()
    except urllib.error.HTTPError as exc:
        status, raw = exc.code, exc.read().decode("utf-8", "replace")
    try:
        return status, json.loads(raw)
    except json.JSONDecodeError:
        return status, raw


def run_scenarios(suite_id: str, kind: str, source: str, db: Db, scenarios, setup, cleanup,
                  out: Path, log: Path, extra_runtime: dict | None = None) -> int:
    """Executes (id, title, function, test_ids) tuples and writes one suite artifact.

    Every scenario runs even after a failure. A scenario without a check is a failure, and
    only the test IDs of passing scenarios are reported as covered.
    """
    started = now()
    results, lines, runtime = [], [], dict(extra_runtime or {})
    for sid, title, fn, test_ids in scenarios:
        checks: list[dict] = []

        def check(name, ok, detail=None):
            checks.append({"name": name, "ok": bool(ok), "detail": detail})
            if not ok:
                raise AssertionError(name)

        reason = None
        try:
            if "postgres_server_version" not in runtime:
                runtime["postgres_server_version"] = db.sql("SHOW server_version;")
                runtime["postgres_server_version_num"] = db.sql("SHOW server_version_num;")
            setup()
            fn(check)
            if not checks:
                raise AssertionError("no check executed")
        except Exception as exc:  # noqa: BLE001 - recorded as scenario evidence
            reason = f"{type(exc).__name__}: {exc}"
        ok = reason is None
        results.append({"n": len(results) + 1, "id": sid, "ok": ok, "status": "Pass" if ok else "Fail",
                        "description": title, "test_ids": test_ids, "checks": checks, "reason": reason})
        lines.append(f"{sid} {'Pass' if ok else 'Fail'}: {title}")
        for c in checks:
            suffix = "" if c["ok"] else f": {json.dumps(c['detail'], default=str)}"
            lines.append(f"  {'ok' if c['ok'] else 'NOT OK'} - {c['name']}{suffix}")
        if reason:
            lines.append(f"  reason: {reason}")
    try:
        cleanup()
    except Exception as exc:  # noqa: BLE001
        results[-1].update(ok=False, status="Fail", reason=f"cleanup failed: {exc}")
        lines.append(f"cleanup failed: {exc}")

    passed = sum(r["ok"] for r in results)
    status = "Pass" if results and passed == len(results) == len(scenarios) else "Fail"
    payload = {
        "suite_id": suite_id, "suite_kind": kind, "status": status, "source_file": source,
        "source_sha256": hashlib.sha256((ROOT / source).read_bytes()).hexdigest(),
        "commit_sha": os.environ.get("RTI02_COMMIT_SHA", ""), "pr_head_sha": os.environ.get("RTI02_PR_HEAD_SHA", ""),
        "runtime": runtime, "started_at": started, "finished_at": now(),
        "planned": len(scenarios), "executed": len(results), "passed": passed, "failed": len(results) - passed,
        "tests": results, "covered_test_ids": sorted({t for r in results if r["ok"] for t in r["test_ids"]}),
        "evidence_log": log.name,
    }
    lines.append(f"{suite_id} {status}: {passed}/{len(scenarios)} scenarios passed")
    out.write_text(sanitize(json.dumps(payload, indent=2, default=str)) + "\n", encoding="utf-8")
    log.write_text(sanitize("\n".join(lines)) + "\n", encoding="utf-8")
    print(sanitize("\n".join(lines)))
    return 0 if status == "Pass" else 1
