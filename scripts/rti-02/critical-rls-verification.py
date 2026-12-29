#!/usr/bin/env python3
"""Disposable Critical RLS baseline and target-state verification.

Runs only against the local RTI-02 database URL. Never contacts a hosted project.
A suite is Pass only when every assertion for that suite executed and held.
Missing, skipped or incomplete evidence is not Pass.
"""
from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime, timezone
from pathlib import Path
from typing import Any
from urllib.parse import urlparse

ROOT = Path(__file__).resolve().parents[2]
TABLES = ("custom_exercises", "audit_events", "idempotency_records")
PRIVS = ("SELECT", "INSERT", "UPDATE", "DELETE", "TRUNCATE", "REFERENCES", "TRIGGER", "MAINTAIN")
USER_A = "00000000-0000-4000-8000-00000000c1a1"
USER_B = "00000000-0000-4000-8000-00000000c1b2"
EMAIL_A = "critical.rls.a@example.test"
EMAIL_B = "critical.rls.b@example.test"
PASSWORD_A = "critical-rls-local-only-a"
PASSWORD_B = "critical-rls-local-only-b"
EX_A = "00000000-0000-4000-8000-00000000e001"
EX_A_CHILD = "00000000-0000-4000-8000-00000000e002"
EX_B = "00000000-0000-4000-8000-00000000e003"
# Assertions each suite must execute. A suite that ends with any other count is not Pass.
PLANNED_ASSERTIONS = {
    "CRLS-BASELINE": 24,
    "CRLS-01": 3,
    "CRLS-02": 3,
    "CRLS-03": 21,
    "CRLS-04": 9,
    "CRLS-05": 5,
    "CRLS-06": 8,
    "CRLS-07": 9,
    "CRLS-08": 7,
    "CRLS-09": 1,
    "CRLS-10": 1,
    "CRLS-11": 4,
    "CRLS-12": 14,
}
SUITE_IDS = tuple(PLANNED_ASSERTIONS)


class Fail(Exception):
    pass


def now() -> str:
    return datetime.now(timezone.utc).isoformat()


def redact(text: str) -> str:
    import re

    text = re.sub(r"eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9._-]+", "[REDACTED_JWT]", text)
    text = re.sub(r"sb_(publishable|secret)_[A-Za-z0-9_-]+", "[REDACTED_KEY]", text)
    text = re.sub(r"postgres(ql)?://[^\s]+", "[REDACTED_DB_URL]", text)
    return text


def assert_local_db_url(db_url: str) -> None:
    parsed = urlparse(db_url)
    if parsed.hostname not in {"127.0.0.1", "localhost", "::1"}:
        raise Fail(f"database host {parsed.hostname!r} is not loopback")
    if "supabase.co" in db_url or "pooler.supabase" in db_url:
        raise Fail("database URL looks hosted")


class Db:
    def __init__(self, db_url: str) -> None:
        self.db_url = db_url

    def run(self, sql: str, tuples: bool = True) -> subprocess.CompletedProcess[str]:
        cmd = ["psql", self.db_url, "-v", "ON_ERROR_STOP=1", "-X"]
        if tuples:
            cmd.extend(["-Atq"])
        cmd.extend(["-c", sql])
        return subprocess.run(cmd, capture_output=True, text=True)

    def sql(self, sql: str) -> str:
        result = self.run(sql)
        if result.returncode != 0:
            raise Fail(redact(result.stderr.strip() or result.stdout.strip() or "psql failed"))
        return result.stdout.strip()

    def try_sql(self, sql: str) -> tuple[int, str, str]:
        result = self.run(sql)
        return result.returncode, result.stdout.strip(), result.stderr.strip()

    def file(self, path: Path) -> None:
        result = subprocess.run(
            ["psql", self.db_url, "-v", "ON_ERROR_STOP=1", "-X", "-f", str(path)],
            capture_output=True,
            text=True,
        )
        if result.returncode != 0:
            raise Fail(redact(result.stderr.strip() or result.stdout.strip() or f"failed to apply {path.name}"))


def privilege_map(db: Db, role: str, table: str) -> dict[str, bool]:
    values = []
    for priv in PRIVS:
        values.append(
            f"'{priv.lower()}=' || has_table_privilege('{role}', 'public.{table}', '{priv}')::text"
        )
    raw = db.sql("SELECT " + " || '|' || ".join(values) + ";")
    out: dict[str, bool] = {}
    for part in raw.split("|"):
        key, value = part.split("=", 1)
        out[key.upper()] = value == "true"
    return out


def catalog_lines(db: Db) -> list[str]:
    sql_path = ROOT / "supabase/harness/critical-rls-catalog.sql"
    result = subprocess.run(
        ["psql", db.db_url, "-v", "ON_ERROR_STOP=1", "-X", "-Atq", "-f", str(sql_path)],
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        raise Fail(redact(result.stderr.strip() or "catalog capture failed"))
    return [line for line in result.stdout.splitlines() if line]


def unrelated_catalog(lines: list[str]) -> list[str]:
    skip_prefixes = []
    for table in TABLES:
        skip_prefixes.extend(
            [
                f"table|public|{table}|",
                f"policy|public|{table}|",
                f"grant|public|{table}|",
            ]
        )
    kept = []
    for line in lines:
        if any(line.startswith(prefix) for prefix in skip_prefixes):
            continue
        kept.append(line)
    return kept


def http_json(method: str, url: str, headers: dict[str, str], body: dict[str, Any] | None = None) -> tuple[int, Any]:
    data = None if body is None else json.dumps(body).encode("utf-8")
    req = urllib.request.Request(url, data=data, method=method)
    for key, value in headers.items():
        req.add_header(key, value)
    if body is not None:
        req.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(req, timeout=20) as resp:
            raw = resp.read().decode("utf-8")
            parsed: Any
            try:
                parsed = json.loads(raw) if raw else None
            except json.JSONDecodeError:
                parsed = raw
            return resp.status, parsed
    except urllib.error.HTTPError as exc:
        raw = exc.read().decode("utf-8", errors="replace")
        try:
            parsed = json.loads(raw) if raw else None
        except json.JSONDecodeError:
            parsed = raw
        return exc.code, parsed


def local_status(runtime_root: Path) -> dict[str, str]:
    cli = ROOT / ".tools/supabase-cli/supabase"
    bin_path = str(cli if cli.is_file() else "supabase")
    result = subprocess.run(
        [bin_path, "status", "--output-format", "json"],
        cwd=str(runtime_root),
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        raise Fail("could not read local supabase status")
    payload = json.loads(result.stdout)
    api = payload.get("API_URL") or payload.get("api_url") or ""
    anon = payload.get("ANON_KEY") or payload.get("anon_key") or ""
    service = payload.get("SERVICE_ROLE_KEY") or payload.get("service_role_key") or ""
    if not api or not anon or not service:
        raise Fail("local supabase status is missing API URL or disposable keys")
    host = urlparse(api).hostname
    if host not in {"127.0.0.1", "localhost", "::1"}:
        raise Fail("API URL is not loopback")
    return {"api": api.rstrip("/"), "anon": anon, "service": service}


def gotrue_token(api: str, anon: str, email: str, password: str) -> str:
    status, payload = http_json(
        "POST",
        f"{api}/auth/v1/token?grant_type=password",
        {"apikey": anon, "Authorization": f"Bearer {anon}"},
        {"email": email, "password": password},
    )
    if status != 200 or not isinstance(payload, dict) or not payload.get("access_token"):
        raise Fail(f"GoTrue password grant failed for synthetic user ({status})")
    return str(payload["access_token"])


def rest(
    api: str,
    anon: str,
    method: str,
    path: str,
    token: str | None,
    body: dict[str, Any] | None = None,
    extra: dict[str, str] | None = None,
) -> tuple[int, Any]:
    headers = {"apikey": anon, "Prefer": "return=representation"}
    headers["Authorization"] = f"Bearer {token or anon}"
    if extra:
        headers.update(extra)
    return http_json(method, f"{api}/rest/v1/{path}", headers, body)


class Suite:
    def __init__(self, suite_id: str, evidence_dir: Path, commit: str, pr_head: str, runtime: dict[str, str]) -> None:
        self.suite_id = suite_id
        self.evidence_dir = evidence_dir
        self.commit = commit
        self.pr_head = pr_head
        self.runtime = runtime
        self.started = now()
        self.assertions: list[dict[str, Any]] = []
        self.status = "Not Run"
        self.error: str | None = None

    def check(self, name: str, ok: bool, detail: Any = None) -> None:
        self.assertions.append({"name": name, "ok": bool(ok), "detail": detail})
        if not ok:
            raise Fail(f"{self.suite_id}: {name}")

    def write(self) -> dict[str, Any]:
        tests = [
            {"n": n, "ok": a["ok"], "description": a["name"], "test_ids": [self.suite_id], "detail": a["detail"]}
            for n, a in enumerate(self.assertions, 1)
        ]
        passed = sum(t["ok"] for t in tests)
        payload = {
            "suite_id": self.suite_id,
            "suite_kind": "critical-rls-disposable",
            "status": self.status,
            "source_file": "scripts/rti-02/critical-rls-verification.py",
            "commit_sha": self.commit,
            "pr_head_sha": self.pr_head,
            "runtime": self.runtime,
            "started_at": self.started,
            "finished_at": now(),
            "planned": PLANNED_ASSERTIONS[self.suite_id],
            "executed": len(tests),
            "passed": passed,
            "failed": len(tests) - passed,
            "tests": tests,
            "covered_test_ids": [self.suite_id] if self.status == "Pass" else [],
            "evidence_log": f"{self.suite_id.lower()}.log",
            "error": self.error,
            "production_remediation": "Blocked",
            "ca02_final_closure": "Open",
        }
        artifact = f"{self.suite_id.lower()}.json"
        (self.evidence_dir / artifact).write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")
        (self.evidence_dir / f"{self.suite_id.lower()}.log").write_text(
            redact(json.dumps(payload, indent=2) + "\n"), encoding="utf-8"
        )
        return {
            "suite_id": self.suite_id,
            "status": self.status,
            "evidence_artifact": artifact,
        }


def run_suite(suite: Suite, fn) -> dict[str, Any]:
    try:
        fn(suite)
        planned = PLANNED_ASSERTIONS[suite.suite_id]
        if len(suite.assertions) != planned:
            raise Fail(f"executed {len(suite.assertions)} of {planned} planned assertions")
        suite.status = "Pass"
    except Fail as exc:
        suite.status = "Fail"
        suite.error = str(exc)
    except Exception as exc:  # noqa: BLE001 - fail closed with retained evidence
        suite.status = "Fail"
        suite.error = f"{type(exc).__name__}: {exc}"
    return suite.write()


def baseline_checks(db: Db, suite: Suite) -> None:
    for table in TABLES:
        suite.check(f"{table} exists", db.sql(f"SELECT to_regclass('public.{table}') IS NOT NULL;") == "t")
        owner = db.sql(f"SELECT pg_get_userbyid(relowner) FROM pg_class WHERE oid='public.{table}'::regclass;")
        suite.check(f"{table} owned by postgres", owner == "postgres", owner)
        rls = db.sql(f"SELECT relrowsecurity::text || '|' || relforcerowsecurity::text FROM pg_class WHERE oid='public.{table}'::regclass;")
        suite.check(f"{table} RLS disabled and not forced", rls == "false|false", rls)
        policies = db.sql(f"SELECT count(*) FROM pg_policies WHERE schemaname='public' AND tablename='{table}';")
        suite.check(f"{table} has no policies", policies == "0", policies)
        for role in ("anon", "authenticated", "service_role"):
            privs = privilege_map(db, role, table)
            suite.check(f"{table} {role} has SELECT/INSERT/UPDATE/DELETE", all(privs[p] for p in ("SELECT", "INSERT", "UPDATE", "DELETE")), privs)
    custom_cols = db.sql(
        "SELECT string_agg(column_name, ',' ORDER BY ordinal_position) FROM information_schema.columns "
        "WHERE table_schema='public' AND table_name='custom_exercises';"
    )
    suite.check(
        "custom_exercises columns",
        custom_cols == "id,user_id,name,description,parent_id,sort_order,created_at,updated_at,is_mobility,row_version",
        custom_cols,
    )
    counts = {
        "custom_exercises": db.sql("SELECT count(*) FROM public.custom_exercises;"),
        "audit_events": db.sql("SELECT count(*) FROM public.audit_events;"),
        "idempotency_records": db.sql("SELECT count(*) FROM public.idempotency_records;"),
        "customer_exercise_records": db.sql("SELECT count(*) FROM public.customer_exercise_records;"),
    }
    suite.check("synthetic fixture rows present", counts["custom_exercises"] == "3" and counts["customer_exercise_records"] == "1", counts)
    parent_fk = db.sql(
        "SELECT pg_get_constraintdef(oid) FROM pg_constraint WHERE conname='custom_exercises_parent_id_fkey';"
    )
    suite.check("self FK ON DELETE RESTRICT", "ON DELETE RESTRICT" in parent_fk and "parent_id" in parent_fk, parent_fk)


def test_01(db: Db, suite: Suite) -> None:
    for table in TABLES:
        enabled = db.sql(f"SELECT relrowsecurity FROM pg_class WHERE oid='public.{table}'::regclass;")
        suite.check(f"{table} RLS enabled", enabled == "t", enabled)


def test_02(db: Db, suite: Suite) -> None:
    for table in TABLES:
        forced = db.sql(f"SELECT relforcerowsecurity FROM pg_class WHERE oid='public.{table}'::regclass;")
        suite.check(f"{table} FORCE RLS is off", forced == "f", forced)


def denied_as_role(db: Db, role: str, statement: str) -> bool:
    code, out, err = db.try_sql(f"SET ROLE {role}; {statement}")
    text = (err + out).lower()
    return code != 0 and ("permission denied" in text or "must be owner" in text or "42501" in text)


def rest_denied(status: int, payload: Any) -> bool:
    if status < 400:
        return False
    text = json.dumps(payload).lower() if not isinstance(payload, str) else payload.lower()
    return status in {401, 403} or "42501" in text or "permission denied" in text or "row-level security" in text


def test_03(db: Db, suite: Suite, api: str, anon: str) -> None:
    for table in TABLES:
        privs = privilege_map(db, "anon", table)
        suite.check(f"anon has no table privileges on {table}", not any(privs.values()), privs)
        for statement in (
            f"SELECT 1 FROM public.{table} LIMIT 1;",
            f"INSERT INTO public.{table} (id) VALUES ('00000000-0000-4000-8000-00000000aaaa');",
            f"UPDATE public.{table} SET id=id;",
            f"DELETE FROM public.{table};",
            f"TRUNCATE public.{table};",
        ):
            suite.check(f"anon SQL denied: {statement}", denied_as_role(db, "anon", statement))
        status, payload = rest(api, anon, "GET", f"{table}?select=id", None)
        suite.check(f"anon PostgREST SELECT denied on {table}", rest_denied(status, payload), {"status": status, "payload": payload})


def as_authenticated(db: Db, uid: str, statement: str) -> tuple[int, str, str]:
    sql = (
        "BEGIN; SET LOCAL ROLE authenticated; "
        f"SELECT set_config('request.jwt.claim.sub', '{uid}', true); "
        f"SELECT set_config('request.jwt.claims', '{{\"sub\":\"{uid}\",\"role\":\"authenticated\"}}', true); "
        f"{statement} ROLLBACK;"
    )
    return db.try_sql(sql)


def test_04(db: Db, suite: Suite, api: str, anon: str, token_a: str, token_b: str) -> None:
    privs = privilege_map(db, "authenticated", "custom_exercises")
    suite.check(
        "authenticated has only CRUD on custom_exercises",
        privs == {
            "SELECT": True,
            "INSERT": True,
            "UPDATE": True,
            "DELETE": True,
            "TRUNCATE": False,
            "REFERENCES": False,
            "TRIGGER": False,
            "MAINTAIN": False,
        },
        privs,
    )
    code, out, err = as_authenticated(db, USER_A, "SELECT count(*) FROM public.custom_exercises;")
    suite.check("user A SQL sees only own rows", code == 0 and out.splitlines()[-1] == "2", redact(out + err))
    code, out, err = as_authenticated(
        db,
        USER_A,
        "UPDATE public.custom_exercises SET name='mutated-b' WHERE id='00000000-0000-4000-8000-00000000e003'; SELECT 'updated=' || count(*) FROM public.custom_exercises WHERE name='mutated-b';",
    )
    suite.check("user A cannot update user B row", code == 0 and "updated=0" in out, redact(out + err))
    status, payload = rest(api, anon, "GET", "custom_exercises?select=id,user_id,name", token_a)
    ids = sorted(row["id"] for row in payload) if status == 200 and isinstance(payload, list) else []
    suite.check("user A PostgREST sees own custom_exercises", status == 200 and ids == [EX_A, EX_A_CHILD], {"status": status, "ids": ids})
    status, payload = rest(api, anon, "GET", f"custom_exercises?id=eq.{EX_B}&select=id", token_a)
    suite.check("user A PostgREST cannot see B row", status == 200 and payload == [], {"status": status, "payload": payload})
    status, payload = rest(
        api,
        anon,
        "POST",
        "custom_exercises",
        token_a,
        {
            "id": "00000000-0000-4000-8000-00000000e010",
            "user_id": USER_A,
            "name": "Synthetic insert A",
            "created_at": "2026-12-28T00:00:00+00:00",
            "updated_at": "2026-12-28T00:00:00+00:00",
        },
    )
    suite.check("user A PostgREST insert own row", status in {200, 201}, status)
    status, payload = rest(
        api,
        anon,
        "PATCH",
        "custom_exercises?id=eq.00000000-0000-4000-8000-00000000e010",
        token_a,
        {"name": "Synthetic insert A updated"},
    )
    suite.check("user A PostgREST update own row", status in {200, 204}, status)
    status, payload = rest(api, anon, "DELETE", "custom_exercises?id=eq.00000000-0000-4000-8000-00000000e010", token_a)
    suite.check("user A PostgREST delete own row", status in {200, 204}, status)
    status, payload = rest(api, anon, "GET", "custom_exercises?select=id", token_b)
    ids_b = sorted(row["id"] for row in payload) if status == 200 and isinstance(payload, list) else []
    suite.check("user B PostgREST sees only own row", status == 200 and ids_b == [EX_B], {"status": status, "ids": ids_b})


def test_05(db: Db, suite: Suite, api: str, anon: str, token_a: str) -> None:
    code, out, err = as_authenticated(
        db,
        USER_A,
        "INSERT INTO public.custom_exercises (id, user_id, name, created_at, updated_at) "
        f"VALUES ('00000000-0000-4000-8000-00000000e011', '{USER_B}', 'forged', timestamptz '2026-12-28 00:00:00+00', timestamptz '2026-12-28 00:00:00+00');",
    )
    suite.check("SQL forged owner insert denied", code != 0, redact(out + err))
    code, out, err = as_authenticated(
        db,
        USER_A,
        f"UPDATE public.custom_exercises SET user_id='{USER_B}' WHERE id='{EX_A}';",
    )
    suite.check("SQL owner reassignment denied", code != 0, redact(out + err))
    status, _payload = rest(
        api,
        anon,
        "POST",
        "custom_exercises",
        token_a,
        {
            "id": "00000000-0000-4000-8000-00000000e012",
            "user_id": USER_B,
            "name": "forged-postgrest",
            "created_at": "2026-12-28T00:00:00+00:00",
            "updated_at": "2026-12-28T00:00:00+00:00",
        },
    )
    suite.check("PostgREST forged owner insert denied", status >= 400, status)
    status, _payload = rest(api, anon, "PATCH", f"custom_exercises?id=eq.{EX_A}", token_a, {"user_id": USER_B})
    suite.check("PostgREST owner reassignment denied", status >= 400, status)
    owner = db.sql(f"SELECT user_id FROM public.custom_exercises WHERE id='{EX_A}';")
    suite.check("owned row kept original user_id", owner == USER_A, owner)


def test_06(db: Db, suite: Suite, api: str, anon: str, token_a: str) -> None:
    for table in ("audit_events", "idempotency_records"):
        privs = privilege_map(db, "authenticated", table)
        suite.check(f"authenticated has no privileges on {table}", not any(privs.values()), privs)
        suite.check(
            f"authenticated SQL select denied on {table}",
            denied_as_role(db, "authenticated", f"SELECT 1 FROM public.{table} LIMIT 1;"),
        )
        status, payload = rest(api, anon, "GET", f"{table}?select=id", token_a)
        suite.check(f"authenticated PostgREST denied on {table}", rest_denied(status, payload), {"status": status, "payload": payload})
        status, payload = rest(api, anon, "POST", table, token_a, {"id": "00000000-0000-4000-8000-00000000ffff"})
        suite.check(f"authenticated PostgREST insert denied on {table}", rest_denied(status, payload), {"status": status, "payload": payload})


def test_07(db: Db, suite: Suite, api: str, service: str) -> None:
    for table in TABLES:
        privs = privilege_map(db, "service_role", table)
        suite.check(
            f"service_role retains CRUD on {table}",
            all(privs[p] for p in ("SELECT", "INSERT", "UPDATE", "DELETE")),
            privs,
        )
        count = db.sql(f"SET ROLE service_role; SELECT count(*) FROM public.{table};")
        suite.check(f"service_role SQL can read {table}", count.isdigit(), count)
        status, payload = rest(api, service, "GET", f"{table}?select=id", service)
        suite.check(f"service_role PostgREST can read {table}", status == 200 and isinstance(payload, list), status)


def test_08(db: Db, suite: Suite) -> None:
    current = db.sql("SELECT current_user;")
    suite.check("verification connection is postgres owner", current == "postgres", current)
    for table in TABLES:
        count = db.sql(f"SELECT count(*) FROM public.{table};")
        suite.check(f"postgres owner can read {table}", count.isdigit(), count)
        db.sql(f"UPDATE public.{table} SET id=id;")
        suite.check(f"postgres owner can update {table}", True)


def test_09(db: Db, suite: Suite) -> None:
    definition = db.sql(
        "SELECT pg_get_constraintdef(oid) FROM pg_constraint WHERE conname='custom_exercises_parent_id_fkey';"
    )
    suite.check(
        "custom_exercises self-FK unchanged",
        definition == "FOREIGN KEY (parent_id) REFERENCES custom_exercises(id) ON DELETE RESTRICT"
        or definition == "FOREIGN KEY (parent_id) REFERENCES public.custom_exercises(id) ON DELETE RESTRICT",
        definition,
    )


def test_10(db: Db, suite: Suite) -> None:
    definition = db.sql(
        "SELECT pg_get_constraintdef(oid) FROM pg_constraint "
        "WHERE conname='customer_exercise_records_custom_exercise_id_fkey';"
    )
    suite.check(
        "customer_exercise_records FK to custom_exercises unchanged",
        "REFERENCES" in definition and "custom_exercises" in definition and "ON DELETE RESTRICT" in definition,
        definition,
    )


def test_11(db: Db, suite: Suite, before: dict[str, str]) -> None:
    policy = db.sql(
        "SELECT policyname || '|' || cmd || '|' || roles::text || '|' || COALESCE(qual,'') || '|' || COALESCE(with_check,'') "
        "FROM pg_policies WHERE schemaname='public' AND tablename='customer_exercise_records' ORDER BY policyname;"
    )
    trigger = db.sql(
        "SELECT trigger_name || '|' || action_timing || '|' || event_manipulation || '|' || action_statement "
        "FROM information_schema.triggers WHERE event_object_schema='public' "
        "AND event_object_table='customer_exercise_records' ORDER BY trigger_name, event_manipulation;"
    )
    rls = db.sql(
        "SELECT relrowsecurity::text || '|' || relforcerowsecurity::text FROM pg_class "
        "WHERE oid='public.customer_exercise_records'::regclass;"
    )
    suite.check("customer_exercise_records policy unchanged", policy == before["cer_policy"], {"before": before["cer_policy"], "after": policy})
    suite.check("customer_exercise_records trigger unchanged", trigger == before["cer_trigger"], {"before": before["cer_trigger"], "after": trigger})
    suite.check("customer_exercise_records RLS flags unchanged", rls == before["cer_rls"], {"before": before["cer_rls"], "after": rls})
    suite.check("owner predicate still present", "user_id" in policy and "uid" in policy, policy)


def test_12(db: Db, suite: Suite, before_lines: list[str], after_lines: list[str]) -> None:
    before_u = unrelated_catalog(before_lines)
    after_u = unrelated_catalog(after_lines)
    suite.check("unrelated catalog unchanged", before_u == after_u, {"before": len(before_u), "after": len(after_u)})
    for table in TABLES:
        cols_before = [line for line in before_lines if line.startswith(f"column|{table}|")]
        cols_after = [line for line in after_lines if line.startswith(f"column|{table}|")]
        suite.check(f"{table} columns unchanged", cols_before == cols_after)
        cons_before = [line for line in before_lines if line.startswith(f"constraint|public.{table}|") or line.startswith(f"constraint|{table}|")]
        cons_after = [line for line in after_lines if line.startswith(f"constraint|public.{table}|") or line.startswith(f"constraint|{table}|")]
        suite.check(f"{table} constraints unchanged", cons_before == cons_after)
        idx_before = [line for line in before_lines if f"|{table}|" in line and line.startswith("index|")]
        idx_after = [line for line in after_lines if f"|{table}|" in line and line.startswith("index|")]
        suite.check(f"{table} indexes unchanged", idx_before == idx_after)
    counts_before_after = {
        table: db.sql(f"SELECT count(*) FROM public.{table};") for table in TABLES
    }
    suite.check("synthetic rows preserved", counts_before_after == {"custom_exercises": "3", "audit_events": "1", "idempotency_records": "1"}, counts_before_after)
    policy = db.sql(
        "SELECT count(*) FROM pg_policies WHERE schemaname='public' AND tablename='custom_exercises';"
    )
    suite.check("custom_exercises has exactly one policy", policy == "1", policy)
    for table in ("audit_events", "idempotency_records"):
        n = db.sql(f"SELECT count(*) FROM pg_policies WHERE schemaname='public' AND tablename='{table}';")
        suite.check(f"{table} has no client policies", n == "0", n)


def snapshot_dependent(db: Db) -> dict[str, str]:
    return {
        "cer_policy": db.sql(
            "SELECT policyname || '|' || cmd || '|' || roles::text || '|' || COALESCE(qual,'') || '|' || COALESCE(with_check,'') "
            "FROM pg_policies WHERE schemaname='public' AND tablename='customer_exercise_records' ORDER BY policyname;"
        ),
        "cer_trigger": db.sql(
            "SELECT trigger_name || '|' || action_timing || '|' || event_manipulation || '|' || action_statement "
            "FROM information_schema.triggers WHERE event_object_schema='public' "
            "AND event_object_table='customer_exercise_records' ORDER BY trigger_name, event_manipulation;"
        ),
        "cer_rls": db.sql(
            "SELECT relrowsecurity::text || '|' || relforcerowsecurity::text FROM pg_class "
            "WHERE oid='public.customer_exercise_records'::regclass;"
        ),
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--db-url", required=True)
    parser.add_argument("--evidence-dir", required=True, type=Path)
    parser.add_argument("--runtime-root", required=True, type=Path)
    parser.add_argument("--commit", required=True)
    parser.add_argument("--pr-head", required=True)
    args = parser.parse_args()

    args.evidence_dir.mkdir(parents=True, exist_ok=True)
    results: list[dict[str, Any]] = []
    runtime: dict[str, str] = {}
    summary: dict[str, Any] = {
        "commit_sha": args.commit,
        "pr_head_sha": args.pr_head,
        "started_at": now(),
        "production_remediation": "Blocked",
        "disposable_target_state": "Not Run",
        "ca02_final_closure": "Open",
        "suites": [],
    }
    try:
        assert_local_db_url(args.db_url)
        db = Db(args.db_url)
        version = db.sql("SHOW server_version;")
        if not version.startswith("17."):
            raise Fail(f"PostgreSQL major is not 17: {version}")
        runtime["postgres_server_version"] = version
        runtime["postgres_server_version_num"] = db.sql("SHOW server_version_num;")

        status = local_status(args.runtime_root)
        for email, password in ((EMAIL_A, PASSWORD_A), (EMAIL_B, PASSWORD_B)):
            http_json(
                "POST",
                f"{status['api']}/auth/v1/signup",
                {"apikey": status["anon"], "Authorization": f"Bearer {status['anon']}"},
                {"email": email, "password": password},
            )
        token_a = gotrue_token(status["api"], status["anon"], EMAIL_A, PASSWORD_A)
        token_b = gotrue_token(status["api"], status["anon"], EMAIL_B, PASSWORD_B)
        uid_a = db.sql(f"SELECT id FROM auth.users WHERE email='{EMAIL_A}';")
        uid_b = db.sql(f"SELECT id FROM auth.users WHERE email='{EMAIL_B}';")
        if not uid_a or not uid_b:
            raise Fail("synthetic GoTrue users were not created")
        global USER_A, USER_B
        USER_A = uid_a
        USER_B = uid_b

        db.file(ROOT / "supabase/harness/critical-rls-baseline-fixture.sql")
        db.sql(
            "INSERT INTO public.customers (id, user_id) VALUES "
            f"('00000000-0000-4000-8000-00000000d001', '{uid_a}'),"
            f"('00000000-0000-4000-8000-00000000d002', '{uid_b}');"
            "INSERT INTO public.custom_exercises "
            "(id, user_id, name, description, parent_id, sort_order, created_at, updated_at, is_mobility, row_version) VALUES "
            f"('{EX_A}', '{uid_a}', 'Synthetic squat A', 'fixture', NULL, 1, timestamptz '2026-12-28 00:00:00+00', timestamptz '2026-12-28 00:00:00+00', false, 0),"
            f"('{EX_A_CHILD}', '{uid_a}', 'Synthetic squat A child', NULL, '{EX_A}', 2, timestamptz '2026-12-28 00:00:00+00', timestamptz '2026-12-28 00:00:00+00', false, 0),"
            f"('{EX_B}', '{uid_b}', 'Synthetic bench B', NULL, NULL, 1, timestamptz '2026-12-28 00:00:00+00', timestamptz '2026-12-28 00:00:00+00', true, 0);"
            "INSERT INTO public.audit_events (id, user_id, entity_type, entity_id, action, occurred_at_utc) VALUES "
            f"('00000000-0000-4000-8000-00000000f001', '{uid_a}', 'custom_exercise', '{EX_A}', 'created', timestamptz '2026-12-28 00:00:00+00');"
            "INSERT INTO public.idempotency_records (id, user_id, client_key, scope, resource_id, created_at) VALUES "
            f"('00000000-0000-4000-8000-00000000f101', '{uid_a}', 'synthetic-key-a', 'custom_exercise', '{EX_A}', timestamptz '2026-12-28 00:00:00+00');"
            "INSERT INTO public.customer_exercise_records "
            "(id, customer_id, user_id, custom_exercise_id, value, unit, recorded_at, note, row_version) VALUES "
            f"('00000000-0000-4000-8000-00000000f201', '00000000-0000-4000-8000-00000000d001', '{uid_a}', '{EX_A}', 100.0000, 'kg', date '2026-12-28', 'synthetic', 0);"
        )
        baseline = Suite("CRLS-BASELINE", args.evidence_dir, args.commit, args.pr_head, runtime)
        results.append(run_suite(baseline, lambda suite: baseline_checks(db, suite)))
        if results[-1]["status"] != "Pass":
            raise Fail("baseline fixture assertions failed; target state was not applied")

        before_lines = catalog_lines(db)
        (args.evidence_dir / "critical-rls-catalog-baseline.txt").write_text("\n".join(before_lines) + "\n", encoding="utf-8")
        dependent_before = snapshot_dependent(db)
        db.file(ROOT / "supabase/harness/critical-rls-target-state.sql")
        db.sql("NOTIFY pgrst, 'reload schema';")
        time.sleep(1)
        after_lines = catalog_lines(db)
        (args.evidence_dir / "critical-rls-catalog-target.txt").write_text("\n".join(after_lines) + "\n", encoding="utf-8")
        diff = []
        before_set = set(before_lines)
        after_set = set(after_lines)
        for line in before_lines:
            if line not in after_set:
                diff.append("-" + line)
        for line in after_lines:
            if line not in before_set:
                diff.append("+" + line)
        (args.evidence_dir / "critical-rls-catalog-diff.txt").write_text("\n".join(diff) + "\n", encoding="utf-8")

        mapping = {
            "CRLS-01": lambda suite: test_01(db, suite),
            "CRLS-02": lambda suite: test_02(db, suite),
            "CRLS-03": lambda suite: test_03(db, suite, status["api"], status["anon"]),
            "CRLS-04": lambda suite: test_04(db, suite, status["api"], status["anon"], token_a, token_b),
            "CRLS-05": lambda suite: test_05(db, suite, status["api"], status["anon"], token_a),
            "CRLS-06": lambda suite: test_06(db, suite, status["api"], status["anon"], token_a),
            "CRLS-07": lambda suite: test_07(db, suite, status["api"], status["service"]),
            "CRLS-08": lambda suite: test_08(db, suite),
            "CRLS-09": lambda suite: test_09(db, suite),
            "CRLS-10": lambda suite: test_10(db, suite),
            "CRLS-11": lambda suite: test_11(db, suite, dependent_before),
            "CRLS-12": lambda suite: test_12(db, suite, before_lines, after_lines),
        }
        for suite_id in SUITE_IDS[1:]:
            suite = Suite(suite_id, args.evidence_dir, args.commit, args.pr_head, runtime)
            results.append(run_suite(suite, mapping[suite_id]))

        summary["suites"] = results
        summary["finished_at"] = now()
        if all(item["status"] == "Pass" for item in results) and len(results) == len(SUITE_IDS):
            summary["disposable_target_state"] = "Pass"
        else:
            summary["disposable_target_state"] = "Fail"
    except Fail as exc:
        summary["error"] = str(exc)
        summary["finished_at"] = now()
        present = {item["suite_id"] for item in results}
        for suite_id in SUITE_IDS:
            if suite_id not in present:
                suite = Suite(suite_id, args.evidence_dir, args.commit, args.pr_head, runtime)
                suite.status = "Not Run"
                suite.error = str(exc)
                results.append(suite.write())
        summary["suites"] = results
        summary["disposable_target_state"] = "Fail"
    for item in results:
        print(f"{item['suite_id']} {item['status']}")
    (args.evidence_dir / "critical-rls-summary.json").write_text(json.dumps(summary, indent=2) + "\n", encoding="utf-8")
    return 0 if summary.get("disposable_target_state") == "Pass" else 1


if __name__ == "__main__":
    raise SystemExit(main())
