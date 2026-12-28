#!/usr/bin/env python3
"""RLS-T01..04: read-only Critical RLS baseline and evidence.

This script never creates, alters or grants anything. It records the current
catalog and repository inventory. A suite is Pass only when its approved target
state is actually verified; otherwise it is Blocked with the precise reason.
"""
from __future__ import annotations

import argparse
import re
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from final_verification_common import Blocked, Db, Evidence, q  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
TABLES = ("custom_exercises", "audit_events", "idempotency_records")
ROLES = ("anon", "authenticated", "service_role")
PRIVS = ("SELECT", "INSERT", "UPDATE", "DELETE", "TRUNCATE", "REFERENCES", "TRIGGER", "MAINTAIN")


def tracked() -> list[str]:
    return subprocess.run(["git", "-C", str(ROOT), "ls-files"], cwd=ROOT, capture_output=True,
                          text=True, check=True).stdout.splitlines()


def catalog(db: Db) -> dict:
    result = {}
    for t in TABLES:
        exists = db.sql(f"SELECT to_regclass('public.{t}') IS NOT NULL;") == "t"
        if not exists:
            result[t] = {"exists": False}
            continue
        info = db.obj(
            f"SELECT pg_get_userbyid(c.relowner) AS owner, c.relrowsecurity AS rls_enabled, "
            f"c.relforcerowsecurity AS rls_forced, c.relacl::text AS acl "
            f"FROM pg_class c WHERE c.oid='public.{t}'::regclass")
        info["exists"] = True
        info["policies"] = db.rows(
            f"SELECT policyname, roles::text[] AS roles, cmd, qual, with_check FROM pg_policies "
            f"WHERE schemaname='public' AND tablename={q(t)} ORDER BY policyname")
        info["privileges"] = {
            r: [p for p in PRIVS if db.sql(f"SELECT has_table_privilege('{r}','public.{t}','{p}');") == "t"]
            for r in ROLES}
        info["row_count"] = int(db.sql(f"SELECT count(*) FROM public.{t};"))
        info["constraints"] = db.rows(
            f"SELECT conname, pg_get_constraintdef(oid) AS definition FROM pg_constraint "
            f"WHERE conrelid='public.{t}'::regclass OR confrelid='public.{t}'::regclass ORDER BY conname")
        result[t] = info
    return result


def scan(pattern: str, prefixes: tuple[str, ...]) -> list[dict]:
    rx = re.compile(pattern)
    hits = []
    for rel in tracked():
        if not rel.startswith(prefixes):
            continue
        try:
            lines = (ROOT / rel).read_text(encoding="utf-8", errors="ignore").splitlines()
        except OSError:
            continue
        for n, line in enumerate(lines, 1):
            if rx.search(line):
                hits.append({"file": rel, "line": n, "text": line.strip()[:200]})
    return hits


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--db-url", required=True)
    ap.add_argument("--evidence-dir", required=True, type=Path)
    args = ap.parse_args()
    db = Db(args.db_url)
    ev = Evidence(args.evidence_dir, "critical-rls-baseline", "scripts/rti-02/critical-rls-baseline.py", db)
    before = catalog(db)
    code = ("lib/", "supabase/functions/", "supabase/migrations/", "scripts/", "tool/", ".github/")

    def state():
        return {"catalog": catalog(db)}

    def t01(check, rec):
        refs = scan(r"(?<![A-Za-z0-9_])(custom_exercises|audit_events|idempotency_records|customer_exercise_records)(?![A-Za-z0-9_])", code)
        db_refs = db.rows(
            "SELECT n.nspname || '.' || p.proname AS function FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace "
            "WHERE n.nspname='public' AND p.prosrc ~ '(^|[^a-z_])(custom_exercises|audit_events|idempotency_records)([^a-z_]|$)' "
            "ORDER BY 1")
        cron = db.sql("SELECT count(*) FROM pg_extension WHERE extname IN ('pg_cron','pg_net');")
        rec["observations"].update(
            repository_code_references=refs,
            database_function_references=db_refs,
            scheduling_or_http_extensions=int(cron),
            external_consumers="unknown: deployed Edge Functions, scheduled jobs, BI, legacy and third-party backends were not inspected",
        )
        check("repository and disposable database inventory executed", True)
        raise Blocked("external consumer inventory requires confirmation from the owners of deployed external consumers; "
                      "repository search alone is insufficient (RLS-T01-02)")

    def t02(check, rec):
        cat = catalog(db)
        rec["observations"]["baseline"] = cat
        missing = [t for t in TABLES if not cat[t]["exists"]]
        if missing:
            raise Blocked("target-state test cannot run: tracked migrations do not create "
                          + ", ".join("public." + t for t in missing)
                          + "; remediation is not authorized and external consumers are unconfirmed")
        for t in TABLES:
            check(f"{t}: RLS enabled", cat[t]["rls_enabled"])
            check(f"{t}: anon has no privileges", not cat[t]["privileges"]["anon"], cat[t]["privileges"]["anon"])
            check(f"{t}: service_role retains CRUD",
                  {"SELECT", "INSERT", "UPDATE", "DELETE"} <= set(cat[t]["privileges"]["service_role"]))
        ce = cat["custom_exercises"]
        check("custom_exercises: authenticated has only CRUD",
              sorted(ce["privileges"]["authenticated"]) == sorted(["SELECT", "INSERT", "UPDATE", "DELETE"]),
              ce["privileges"]["authenticated"])
        pols = ce["policies"]
        check("custom_exercises: one authenticated owner policy",
              len(pols) == 1 and pols[0]["policyname"] == "custom_exercises_owner_access"
              and pols[0]["roles"] == ["authenticated"] and pols[0]["cmd"] == "ALL", pols)
        for t in ("audit_events", "idempotency_records"):
            check(f"{t}: no client policies", not cat[t]["policies"], cat[t]["policies"])
            check(f"{t}: authenticated has no privileges", not cat[t]["privileges"]["authenticated"],
                  cat[t]["privileges"]["authenticated"])
        # Catalog checks alone do not prove two-user behavior.
        raise Blocked("catalog matches the target state; two-user behavioral verification (RLS-T02-03..07) "
                      "must be executed with the separately authorized remediation")

    def t03(check, rec):
        legacy = scan(r"""\.from\(\s*['"](custom_exercises|audit_events|idempotency_records)['"]\s*\)""", ("lib/",))
        coach = scan(r"""(?:\.from\(\s*|tableName\s*=\s*)['"]coach_entities['"]""", ("lib/",))
        fk = db.sql("SELECT to_regclass('public.customer_exercise_records') IS NOT NULL;") == "t"
        rec["observations"].update(
            flutter_direct_calls_to_critical_tables=legacy,
            flutter_coach_entities_call_sites=[{"file": h["file"], "line": h["line"]} for h in coach],
            customer_exercise_records_exists=fk,
            flutter_tests="Not Run by this database harness; see Flutter CI",
        )
        check("Flutter has no direct call to the three Critical tables", not legacy, legacy)
        check("Flutter uses coach_entities", bool(coach))
        raise Blocked("application regression against the remediated target state was not run; "
                      "the target state is absent and dependent customer_exercise_records table "
                      + ("exists" if fk else "is absent") + " in the disposable database")

    def t04(check, rec):
        after = catalog(db)
        check("read-only baseline left the three tables unchanged", after == before)
        secrets = scan(r"sb_secret_[A-Za-z0-9_-]{10,}", ("lib/",))
        check("no Supabase secret key literal in Flutter code", not secrets,
              [{"file": h["file"], "line": h["line"]} for h in secrets])
        rec["observations"]["dependency"] = "RLS-T04 requires RLS-T01, RLS-T02 and RLS-T03"
        raise Blocked("CI/evidence/rollout gate depends on RLS-T01..T03; Security Advisor and deployment approval "
                      "require a separately authorized deployment")

    tests = [
        ("RLS-T01", "External consumer inventory", t01),
        ("RLS-T02", "Three-table target-state catalog and role matrix", t02),
        ("RLS-T03", "Current application regression", t03),
        ("RLS-T04", "CI, evidence and rollout gate", t04),
    ]
    for sid, title, fn in tests:
        ev.run(sid, title, fn, "read-only database observer; no role or policy changes", state)
    return ev.exit_code()


if __name__ == "__main__":
    sys.exit(main())
