"""Shared helpers for the disposable-runtime GoTrue, outbox and Critical RLS evidence."""
from __future__ import annotations

import datetime as dt
import hashlib
import json
import os
import re
import subprocess
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SECRET_VALUES: list[str] = []


def now() -> str:
    return dt.datetime.now(dt.timezone.utc).isoformat(timespec="milliseconds")


def q(value) -> str:
    if value is None:
        return "NULL"
    return "'" + str(value).replace("'", "''") + "'"


def remember(value):
    if isinstance(value, str) and len(value) >= 8 and value not in SECRET_VALUES:
        SECRET_VALUES.append(value)
    return value


def sanitize(text: str) -> str:
    for value in sorted(SECRET_VALUES, key=len, reverse=True):
        text = text.replace(value, "[REDACTED]")
    text = re.sub(r"eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9._-]+", "[REDACTED_JWT]", text)
    text = re.sub(r"sb_(publishable|secret)_[A-Za-z0-9_-]+", "[REDACTED_KEY]", text)
    text = re.sub(r"postgres(ql)?://[^\s\"']+", "[REDACTED_DB_URL]", text)
    return text


def require_loopback(url: str) -> str:
    parsed = urllib.parse.urlparse(url or "")
    if parsed.hostname not in {"127.0.0.1", "localhost", "::1"}:
        raise RuntimeError("refusing a non-loopback target")
    return url.rstrip("/")


class Db:
    def __init__(self, url: str):
        self.url = require_loopback(url)

    def sql(self, text: str) -> str:
        proc = subprocess.run(
            ["psql", self.url, "-X", "-At", "-q", "-v", "ON_ERROR_STOP=1"],
            input=text, capture_output=True, text=True, timeout=60,
        )
        if proc.returncode != 0:
            raise RuntimeError(sanitize(proc.stderr.strip()))
        return proc.stdout.strip()

    def json(self, select: str):
        out = self.sql(f"SELECT COALESCE(({select})::text, 'null');")
        return json.loads(out) if out else None

    def obj(self, select: str):
        return self.json(f"SELECT row_to_json(x) FROM ({select}) x")

    def rows(self, select: str):
        return self.json(f"SELECT COALESCE(json_agg(x), '[]'::json) FROM ({select}) x")


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


OPENER = urllib.request.build_opener(urllib.request.ProxyHandler({}), NoRedirect())


def http(base: str, method: str, path: str, body=None, token: str | None = None, key: str | None = None):
    require_loopback(base)
    headers = {"Content-Type": "application/json"}
    if key:
        headers["apikey"] = key
    if token:
        headers["Authorization"] = "Bearer " + token
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(base.rstrip("/") + path, data=data, headers=headers, method=method)
    try:
        with OPENER.open(req, timeout=20) as response:
            status, raw = response.status, response.read().decode("utf-8", "replace")
    except urllib.error.HTTPError as exc:
        status, raw = exc.code, exc.read().decode("utf-8", "replace")
    try:
        value = json.loads(raw) if raw else None
    except json.JSONDecodeError:
        value = raw
    if isinstance(value, dict):
        for k in ("access_token", "refresh_token", "hashed_token", "email_otp"):
            remember(value.get(k))
    return status, value


def error_code(status, value):
    if isinstance(value, dict):
        return value.get("error_code") or value.get("code") if status >= 400 else value.get("code")
    return f"http_{status}" if status >= 400 else None


def local_status(runtime_root: str, cli: str) -> dict:
    proc = subprocess.run([cli, "status", "--output-format", "json"], cwd=runtime_root,
                          capture_output=True, text=True, timeout=60)
    data = json.loads(proc.stdout)
    for k in ("ANON_KEY", "SERVICE_ROLE_KEY", "JWT_SECRET", "PUBLISHABLE_KEY", "SECRET_KEY"):
        remember(data.get(k))
    require_loopback(data.get("API_URL", ""))
    return data


class Blocked(Exception):
    """A required behavior cannot be demonstrated; never converted to Pass."""


class Evidence:
    def __init__(self, evidence_dir: Path, kind: str, source: str, db: Db | None):
        self.dir = Path(evidence_dir)
        self.dir.mkdir(parents=True, exist_ok=True)
        self.kind = kind
        self.source = source
        self.db = db
        self.commit = os.environ.get("RTI02_COMMIT_SHA") or subprocess.run(
            ["git", "-C", str(ROOT), "rev-parse", "HEAD"], capture_output=True, text=True).stdout.strip()
        self.pr_head = os.environ.get("RTI02_PR_HEAD_SHA", "")
        self.runtime = {"postgres_server_version": "", "postgres_server_version_num": ""}
        if db is not None:
            try:
                self.runtime = {
                    "postgres_server_version": db.sql("SHOW server_version;"),
                    "postgres_server_version_num": db.sql("SHOW server_version_num;"),
                }
            except Exception:  # noqa: BLE001
                pass
        manifest_path = self.dir / "runtime-manifest.json"
        if manifest_path.is_file():
            try:
                manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
                for key in ("supabase_cli_version", "postgres_configured_image", "postgres_image_repo_digest",
                            "github_actions_run_id"):
                    if manifest.get(key):
                        self.runtime[key] = manifest[key]
            except (OSError, ValueError):
                pass
        self.results: dict[str, str] = {}

    def run(self, suite_id: str, title: str, fn, context: str, state_fn=None, extra: dict | None = None):
        started = now()
        record = {
            "n": 1, "id": suite_id, "description": f"[{suite_id}] {title}", "test_ids": [suite_id],
            "user_context": context, "ok": False, "status": "Fail", "error_code": None,
            "assertions": [], "observations": {}, "final_db_state": None,
        }

        def check(name: str, condition, detail=None):
            record["assertions"].append({"name": name, "ok": bool(condition), "detail": detail})
            if not condition:
                raise AssertionError(f"{name}: {detail}" if detail is not None else name)

        try:
            if self.db is None:
                raise RuntimeError("database unavailable")
            fn(check, record)
            check("at least one assertion executed", len(record["assertions"]) > 0)
            record["status"] = "Pass"
        except Blocked as exc:
            record["status"] = "Blocked"
            record["reason"] = str(exc)
        except Exception as exc:  # noqa: BLE001
            record["status"] = "Fail"
            record["reason"] = sanitize(f"{type(exc).__name__}: {exc}")
            if record["error_code"] is None:
                record["error_code"] = type(exc).__name__
        if state_fn is not None and self.db is not None:
            try:
                record["final_db_state"] = state_fn()
            except Exception as exc:  # noqa: BLE001
                record["status"] = "Fail"
                record["reason"] = sanitize(f"final state capture failed: {exc}")
        # Keep the codes returned by negative probes. Successful business codes are excluded.
        success_codes = {"created", "accepted", "rejected", "delivery_queued", "revoked", "blocked",
                         "archived", "reactivated"}
        observed = []
        for response in record["observations"].get("responses", []):
            code = response.get("code")
            if code and code not in success_codes and code not in observed:
                observed.append(code)
        for response in record["observations"].get("anonymous", {}).values():
            code = response.get("code")
            if code and code not in observed:
                observed.append(code)
        record["observed_error_codes"] = observed
        if record["error_code"] is None and observed:
            record["error_code"] = observed[0]
        if record["status"] == "Blocked" and record["error_code"] is None:
            record["error_code"] = "blocked"
        record["ok"] = record["status"] == "Pass"
        self.write(suite_id, record, started, extra)
        return record

    def write(self, suite_id: str, record: dict, started: str, extra: dict | None = None):
        name = suite_id.lower()
        source = ROOT / self.source
        payload = {
            "suite_id": suite_id,
            "suite_kind": self.kind,
            "status": record["status"],
            "source_file": self.source,
            "source_sha256": hashlib.sha256(source.read_bytes()).hexdigest() if source.is_file() else None,
            "commit_sha": self.commit,
            "pr_head_sha": self.pr_head,
            "runtime": self.runtime,
            "started_at": started,
            "finished_at": now(),
            "planned": 1,
            "executed": 1,
            "passed": int(record["ok"]),
            "failed": int(not record["ok"]),
            "tests": [record],
            "covered_test_ids": [suite_id],
            "evidence_log": f"{name}.log",
        }
        if extra:
            payload.update(extra)
        (self.dir / f"{name}.json").write_text(sanitize(json.dumps(payload, indent=2, default=str)) + "\n", encoding="utf-8")
        lines = [f"{suite_id} {record['status']}: {record['description']}", f"user_context: {record['user_context']}"]
        for a in record["assertions"]:
            lines.append(f"  {'ok' if a['ok'] else 'NOT OK'} - {a['name']}")
        if record.get("reason"):
            lines.append(f"reason: {record['reason']}")
        lines.append("final_db_state: " + json.dumps(record["final_db_state"], default=str, sort_keys=True))
        (self.dir / f"{name}.log").write_text(sanitize("\n".join(lines)) + "\n", encoding="utf-8")
        self.results[suite_id] = record["status"]
        print(f"{suite_id} {record['status']}" + (f": {sanitize(record['reason'])}" if record.get("reason") else ""), flush=True)

    def exit_code(self) -> int:
        return 0 if self.results and all(v == "Pass" for v in self.results.values()) else 1


def cleanup_users(db: Db, email_pattern: str) -> None:
    """Remove only synthetic users whose email matches the suite-specific pattern."""
    db.sql(f"""
BEGIN;
CREATE TEMP TABLE fv_users ON COMMIT DROP AS
  SELECT id FROM auth.users WHERE lower(email) LIKE lower({q(email_pattern)});
DELETE FROM public.in_app_notifications WHERE recipient_user_id IN (SELECT id FROM fv_users);
DELETE FROM public.notification_outbox o
WHERE o.resource_id IN (SELECT id FROM public.coach_athlete_invitations WHERE coach_user_id IN (SELECT id FROM fv_users))
   OR o.resource_id IN (SELECT id FROM public.coach_athlete_relationships WHERE coach_user_id IN (SELECT id FROM fv_users));
DELETE FROM public.coach_athlete_audit_events WHERE actor_user_id IN (SELECT id FROM fv_users)
   OR (actor_user_id IS NULL AND resource_id IN
       (SELECT id FROM public.coach_athlete_invitations WHERE coach_user_id IN (SELECT id FROM fv_users)));
DELETE FROM public.operation_idempotency WHERE actor_user_id IN (SELECT id FROM fv_users);
DELETE FROM public.coach_athlete_relationships WHERE coach_user_id IN (SELECT id FROM fv_users);
DELETE FROM public.athlete_coach_blocks WHERE coach_user_id IN (SELECT id FROM fv_users);
DELETE FROM public.coach_customer_athlete_mappings WHERE coach_user_id IN (SELECT id FROM fv_users);
DELETE FROM public.coach_athlete_invitations WHERE coach_user_id IN (SELECT id FROM fv_users);
DELETE FROM public.athlete_profiles WHERE user_id IN (SELECT id FROM fv_users);
DELETE FROM public.coach_entities WHERE user_id IN (SELECT id FROM fv_users);
DELETE FROM auth.users WHERE id IN (SELECT id FROM fv_users);
COMMIT;
""")


def wait_for(fn, timeout: float = 20.0, interval: float = 0.25):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        value = fn()
        if value:
            return value
        time.sleep(interval)
    return None
