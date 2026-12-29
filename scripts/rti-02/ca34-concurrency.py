#!/usr/bin/env python3
"""CA34-CONCURRENCY: independent-session Coach-Athlete race suite.

Every scenario uses distinct PostgreSQL backends (separate psql processes):
  * session A runs its command inside an open transaction, then parks on a gate
    advisory lock held by a third "gate" connection;
  * session B starts only after A is observed parked, and must be observed in a
    real lock wait whose blocker is A (pg_blocking_pids) - otherwise the scenario
    fails as "no overlap";
  * the gate is released, A commits, B completes; outcomes, commit order, final
    database state, duplicates and deadlocks are asserted.
Disposable local database only. Fixture rows use per-scenario synthetic UUIDs and
are removed before and after each scenario. Standard library only.
"""
from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile
import time
from pathlib import Path

GATE_BASE = 873400000
POLL_TIMEOUT = 20.0


def utc_now() -> str:
    return dt.datetime.now(dt.timezone.utc).isoformat(timespec="milliseconds")


class Db:
    def __init__(self, url: str, log):
        self.url = url
        self.log = log

    def query(self, sql: str, app: str = "ca34-orchestrator") -> str:
        env = dict(os.environ, PGAPPNAME=app)
        proc = subprocess.run(
            ["psql", self.url, "-X", "-At", "-v", "ON_ERROR_STOP=1", "-c", sql],
            capture_output=True, text=True, env=env, timeout=60,
        )
        if proc.returncode != 0:
            raise RuntimeError(f"psql failed ({proc.returncode}): {proc.stderr.strip()}")
        return proc.stdout.strip()

    def script(self, sql: str, app: str = "ca34-orchestrator") -> None:
        env = dict(os.environ, PGAPPNAME=app)
        proc = subprocess.run(
            ["psql", self.url, "-X", "-At", "-q", "-v", "ON_ERROR_STOP=1"],
            input=sql, capture_output=True, text=True, env=env, timeout=60,
        )
        if proc.returncode != 0:
            raise RuntimeError(f"psql script failed ({proc.returncode}): {proc.stderr.strip()}")


def uid(scn: int, suffix: str) -> str:
    return f"00000000-0000-4000-81c{scn:x}-0000000000{suffix}"


def prefix(scn: int) -> str:
    return f"00000000-0000-4000-81c{scn:x}-%"


def cleanup_sql(scn: int) -> str:
    p = prefix(scn)
    return f"""
DELETE FROM public.notification_outbox o
WHERE o.resource_id IN (SELECT id FROM public.coach_athlete_invitations WHERE coach_user_id::text LIKE '{p}')
   OR o.resource_id IN (SELECT id FROM public.coach_athlete_relationships WHERE coach_user_id::text LIKE '{p}');
DELETE FROM public.coach_athlete_audit_events WHERE actor_user_id::text LIKE '{p}';
DELETE FROM public.operation_idempotency WHERE actor_user_id::text LIKE '{p}';
DELETE FROM public.coach_athlete_relationships WHERE coach_user_id::text LIKE '{p}';
DELETE FROM public.athlete_coach_blocks WHERE coach_user_id::text LIKE '{p}';
DELETE FROM public.coach_customer_athlete_mappings WHERE coach_user_id::text LIKE '{p}';
DELETE FROM public.coach_athlete_invitations WHERE coach_user_id::text LIKE '{p}';
DELETE FROM public.athlete_profiles WHERE user_id::text LIKE '{p}';
DELETE FROM auth.users WHERE id::text LIKE '{p}';
"""


def user_sql(user_id: str, email: str) -> str:
    return f"""
INSERT INTO auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  created_at, updated_at, raw_app_meta_data, raw_user_meta_data, is_super_admin)
VALUES ('00000000-0000-0000-0000-000000000000', '{user_id}', 'authenticated', 'authenticated', '{email}',
  'ca34-local-only-not-a-password', now(), now(), now(), '{{"provider":"email","providers":["email"]}}', '{{}}', false);
"""


def customer_sql(coach: str, cid: str) -> str:
    return f"""
INSERT INTO public.coach_entities (user_id, type, id, scope_id, payload, deleted)
VALUES ('{coach}', 'customer', '{cid}', '', '{{"id":"{cid}","isArchived":false}}', false);
"""


def invite_sql(coach: str, cid: str, email: str, token: str) -> str:
    return f"""
WITH i AS (
  INSERT INTO public.coach_athlete_invitations (coach_user_id, customer_id, recipient_email, token_hash)
  VALUES ('{coach}', '{cid}', '{email}', pg_catalog.sha256(convert_to('{token}', 'UTF8')))
  RETURNING id
)
INSERT INTO public.notification_outbox (event_id, channel, resource_type, resource_id, template_key, payload,
  secret_payload_ciphertext, secret_key_version)
SELECT gen_random_uuid(), 'email', 'invitation', i.id, 'coach_athlete_invitation',
       jsonb_build_object('invitation_id', i.id), public.coach_athlete_encrypt_delivery_secret('{token}'), 'v1'
FROM i;
"""


def inv(coach: str, cid: str) -> str:
    # Resolved by the orchestrator (as postgres) after setup; client roles cannot read the table.
    return f"{{{{inv:{coach}:{cid}}}}}"


def mapping(coach: str, cid: str) -> str:
    return f"{{{{map:{coach}:{cid}}}}}"


def resolve(db: Db, sql: str) -> str:
    def lookup(match):
        kind, coach, cid = match.group(1), match.group(2), match.group(3)
        table = "coach_athlete_invitations" if kind == "inv" else "coach_customer_athlete_mappings"
        value = db.query(f"SELECT id FROM public.{table} WHERE coach_user_id = '{coach}' "
                         f"AND customer_id = '{cid}' ORDER BY created_at LIMIT 1")
        if not value:
            raise RuntimeError(f"fixture {kind} {coach}/{cid} not found")
        return f"'{value}'::uuid"
    return re.sub(r"\{\{(inv|map):([0-9a-f-]+):([^}]+)\}\}", lookup, sql)


def rpc(expr: str) -> str:
    return f"SELECT 'result|' || ({expr})::text;"


def accept(inv_expr: str, token: str, key: str) -> str:
    return rpc(f"public.accept_coach_athlete_invitation({inv_expr}, '{token}', '{key}')")


class Session:
    def __init__(self, db: Db, scn_id: str, name: str, actor: str | None, op_sql: str, gate: int | None, workdir: Path):
        self.app = f"ca34-{scn_id}-{name}"
        self.name = name
        self.out_path = workdir / f"{scn_id}-{name}.out"
        lines = [
            "\\set ON_ERROR_STOP on",
            "SELECT 'pid|' || pg_backend_pid();",
            "BEGIN;",
            "SELECT 'begin_at|' || clock_timestamp();",
        ]
        if actor:
            lines += [
                f"SELECT 'claim|' || set_config('request.jwt.claim.sub', '{actor}', true);",
                "SET LOCAL ROLE authenticated;",
            ]
        lines += [op_sql, "RESET ROLE;", "SELECT 'op_done_at|' || clock_timestamp();"]
        if gate is not None:
            lines += [f"SELECT 'gate_released|' || pg_advisory_xact_lock({gate})::text;"]
        # Sampled before COMMIT: once the commit releases B, B can finish before this client
        # sends another statement, so a later sample does not bound the commit time.
        lines += ["SELECT 'committing_at|' || clock_timestamp();", "COMMIT;"]
        self.sql = "\n".join(lines) + "\n"
        env = dict(os.environ, PGAPPNAME=self.app)
        self.out = open(self.out_path, "w", encoding="utf-8")
        self.proc = subprocess.Popen(
            ["psql", db.url, "-X", "-At", "-v", "ON_ERROR_STOP=1"],
            stdin=subprocess.PIPE, stdout=self.out, stderr=subprocess.STDOUT, text=True, env=env,
        )
        self.proc.stdin.write(self.sql)
        self.proc.stdin.close()

    def wait(self, timeout: float) -> int | None:
        try:
            return self.proc.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            return None

    def kill(self) -> None:
        if self.proc.poll() is None:
            self.proc.kill()
            self.proc.wait()

    def parsed(self) -> dict:
        self.out.flush()
        text = self.out_path.read_text(encoding="utf-8")
        values: dict = {"raw": text}
        for line in text.splitlines():
            if "|" in line:
                k, v = line.split("|", 1)
                if k in {"pid", "begin_at", "result", "op_done_at", "committing_at"}:
                    values[k] = v
        if "result" in values:
            try:
                values["result_json"] = json.loads(values["result"])
            except json.JSONDecodeError:
                values["result_json"] = values["result"]
        values["deadlock"] = "40P01" in text or "deadlock detected" in text
        values["error"] = next((l for l in text.splitlines() if l.startswith(("ERROR", "psql:"))), None)
        return values


class Gate:
    def __init__(self, db: Db, key: int, scn_id: str):
        self.key = key
        env = dict(os.environ, PGAPPNAME=f"ca34-{scn_id}-gate")
        self.proc = subprocess.Popen(
            ["psql", db.url, "-X", "-At", "-q", "-v", "ON_ERROR_STOP=1"],
            stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, text=True, env=env,
        )
        self.proc.stdin.write(f"SELECT pg_advisory_lock({key});\n")
        self.proc.stdin.flush()

    def release(self) -> None:
        if self.proc.poll() is None:
            self.proc.stdin.write(f"SELECT pg_advisory_unlock({self.key});\n\\q\n")
            self.proc.stdin.close()
            try:
                self.proc.wait(timeout=10)
            except subprocess.TimeoutExpired:
                self.proc.kill()


def poll(fn, timeout: float = POLL_TIMEOUT, interval: float = 0.05):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        value = fn()
        if value:
            return value
        time.sleep(interval)
    return None


def run_scenario(db: Db, sc: dict, idx: int, workdir: Path) -> dict:
    scn = sc["num"]
    scn_id = sc["id"]
    gate = GATE_BASE + scn
    record = {
        "scenario_id": scn_id, "title": sc["title"], "test_ids": sc["test_ids"],
        "expected": sc["expected_text"], "started_at": utc_now(), "status": "Fail",
        "evidence": {}, "checks": [],
    }
    a = b = g = None
    try:
        db.script(cleanup_sql(scn))
        db.script(sc["setup"])
        g = Gate(db, gate, scn_id)
        if not poll(lambda: db.query(
                f"SELECT 1 FROM pg_locks l JOIN pg_stat_activity s ON s.pid = l.pid "
                f"WHERE s.application_name = 'ca34-{scn_id}-gate' AND l.locktype = 'advisory' "
                f"AND l.objid = {gate} AND l.granted")):
            record["status"] = "Blocked"
            record["reason"] = "gate connection could not acquire the barrier lock"
            return record
        a_sql, b_sql = resolve(db, sc["a_sql"]), resolve(db, sc["b_sql"])
        record["evidence"]["session_a_command"] = a_sql
        record["evidence"]["session_b_command"] = b_sql
        a = Session(db, scn_id, "A", sc["a_actor"], a_sql, gate, workdir)
        a_parked = poll(lambda: db.query(
            f"SELECT s.pid FROM pg_stat_activity s JOIN pg_locks l ON l.pid = s.pid "
            f"WHERE s.application_name = '{a.app}' AND l.locktype = 'advisory' AND l.objid = {gate} "
            f"AND NOT l.granted AND s.xact_start IS NOT NULL"))
        if not a_parked:
            a.kill()
            parsed = a.parsed()
            record["status"] = "Blocked"
            record["reason"] = ("session A did not reach the barrier with an open transaction: "
                                + (parsed.get("error") or "timeout"))
            record["evidence"]["session_a"] = parsed
            return record
        record["evidence"]["barrier_a_parked"] = {"pid": int(a_parked), "observed_at": utc_now()}
        if sc.get("between"):
            db.script(sc["between"])
            record["evidence"]["between_step"] = sc["between_text"]
        b = Session(db, scn_id, "B", sc["b_actor"], b_sql, None, workdir)
        b_wait = poll(lambda: db.query(
            f"SELECT json_build_object('pid', s.pid, 'locktype', l.locktype, 'mode', l.mode, "
            f"'classid', l.classid, 'objid', l.objid, 'blocking_pids', pg_blocking_pids(s.pid), "
            f"'wait_event_type', s.wait_event_type, 'wait_event', s.wait_event, 'a_state', "
            f"(SELECT a2.state || '/' || COALESCE(a2.wait_event, '') FROM pg_stat_activity a2 WHERE a2.pid = {int(a_parked)}))"
            f"::text FROM pg_stat_activity s JOIN pg_locks l ON l.pid = s.pid AND NOT l.granted "
            f"WHERE s.application_name = '{b.app}' AND {int(a_parked)} = ANY (pg_blocking_pids(s.pid)) LIMIT 1"))
        record["evidence"]["b_lock_wait"] = json.loads(b_wait) if b_wait else None
        b_early = b.proc.poll() is not None
        g.release()
        a_code = a.wait(30)
        b_code = b.wait(30)
        pa, pb = a.parsed(), b.parsed()
        record["evidence"]["session_a"] = {k: v for k, v in pa.items() if k != "raw"} | {"exit_code": a_code}
        record["evidence"]["session_b"] = {k: v for k, v in pb.items() if k != "raw"} | {"exit_code": b_code}
        record["evidence"]["distinct_backends"] = (pa.get("pid") is not None and pb.get("pid") is not None
                                                   and pa.get("pid") != pb.get("pid"))
        checks = []

        def check(name, ok, detail=None):
            checks.append({"name": name, "ok": bool(ok), "detail": detail})

        check("independent backends (distinct pids)", record["evidence"]["distinct_backends"],
              {"a_pid": pa.get("pid"), "b_pid": pb.get("pid")})
        check("overlap: B observed in a lock wait blocked by A while A's transaction was open",
              b_wait is not None and not b_early, record["evidence"]["b_lock_wait"])
        check("both sessions exited cleanly", a_code == 0 and b_code == 0, {"a": a_code, "b": b_code})
        check("no deadlock", not pa["deadlock"] and not pb["deadlock"])
        order_ok = (pa.get("committing_at") and pb.get("op_done_at")
                    and db.query(f"SELECT '{pa['committing_at']}'::timestamptz <= '{pb['op_done_at']}'::timestamptz") == "t")
        check("observable order: B's command completed only after A reached its commit", order_ok,
              {"a_committing_at": pa.get("committing_at"), "b_op_done_at": pb.get("op_done_at")})
        ra = pa.get("result_json") if isinstance(pa.get("result_json"), dict) else {}
        rb = pb.get("result_json") if isinstance(pb.get("result_json"), dict) else {}
        check(f"session A outcome {sc['a_expect']}", sc["a_check"](ra), ra or pa.get("result"))
        check(f"session B outcome {sc['b_expect']}", sc["b_check"](rb, ra), rb or pb.get("result"))
        for name, sql in sc["final"]:
            value = db.query(sql)
            check(f"final state: {name}", value == "t", value)
        record["checks"] = checks
        record["status"] = "Pass" if all(c["ok"] for c in checks) else "Fail"
        return record
    except Exception as exc:  # noqa: BLE001 - reported as scenario evidence
        record["status"] = "Blocked"
        record["reason"] = f"harness error: {exc}"
        return record
    finally:
        for s in (a, b):
            if s is not None:
                s.kill()
        if g is not None:
            g.release()
        try:
            db.script(cleanup_sql(scn))
        except Exception as exc:  # noqa: BLE001
            record["cleanup_error"] = str(exc)
        record["finished_at"] = utc_now()


def scenarios() -> list[dict]:
    out = []

    # C1: same-email invitations from two Coaches accepted concurrently (ID-023, INV-021).
    n = 1; c1, c2, a1 = uid(n, "c1"), uid(n, "c2"), uid(n, "a1"); em = "ca34.cc1.a1@example.test"
    out.append(dict(
        num=n, id="C1", title="Same-email invitations from two Coaches accepted concurrently",
        test_ids=["ID-023", "INV-021", "INV-008", "ID-013"],
        expected_text="A accepted; B invitation_unavailable; one profile, one mapping, one Active relationship; loser Invalidated",
        setup=user_sql(c1, "ca34.cc1.c1@example.test") + user_sql(c2, "ca34.cc1.c2@example.test") + user_sql(a1, em)
        + customer_sql(c1, "cc1-c1") + customer_sql(c2, "cc1-c2")
        + invite_sql(c1, "cc1-c1", em, "cc1-tok-1") + invite_sql(c2, "cc1-c2", em, "cc1-tok-2"),
        a_actor=a1, a_sql=accept(inv(c1, "cc1-c1"), "cc1-tok-1", "cc1-k-a"),
        b_actor=a1, b_sql=accept(inv(c2, "cc1-c2"), "cc1-tok-2", "cc1-k-b"),
        a_expect="accepted", a_check=lambda r: r.get("code") == "accepted",
        b_expect="invitation_unavailable", b_check=lambda r, ra: r.get("code") == "invitation_unavailable",
        final=[
            ("exactly one AthleteProfile for the Auth user", f"SELECT count(*) = 1 FROM public.athlete_profiles WHERE user_id = '{a1}'"),
            ("exactly one Active relationship and one mapping",
             f"SELECT (SELECT count(*) FROM public.coach_athlete_relationships r JOIN public.athlete_profiles p ON p.id = r.athlete_profile_id WHERE p.user_id = '{a1}' AND r.status = 'active') = 1 "
             f"AND (SELECT count(*) FROM public.coach_customer_athlete_mappings m JOIN public.athlete_profiles p ON p.id = m.athlete_profile_id WHERE p.user_id = '{a1}') = 1"),
            ("winner Accepted, loser Invalidated(active_relationship_exists), no Pending left",
             f"SELECT (SELECT status FROM public.coach_athlete_invitations WHERE coach_user_id = '{c1}') = 'accepted' "
             f"AND (SELECT status || ':' || invalidated_reason FROM public.coach_athlete_invitations WHERE coach_user_id = '{c2}') = 'invalidated:active_relationship_exists' "
             f"AND NOT EXISTS (SELECT 1 FROM public.coach_athlete_invitations WHERE recipient_email_normalized = '{em}' AND status = 'pending')"),
            ("no delivery secret survives for the group",
             f"SELECT NOT EXISTS (SELECT 1 FROM public.notification_outbox o JOIN public.coach_athlete_invitations i ON i.id = o.resource_id WHERE i.recipient_email_normalized = '{em}' AND o.secret_payload_ciphertext IS NOT NULL)"),
        ]))

    # C2: the same invitation accepted twice concurrently with different keys.
    n = 2; c1, a1 = uid(n, "c1"), uid(n, "a1"); em = "ca34.cc2.a1@example.test"
    out.append(dict(
        num=n, id="C2", title="Same invitation accepted twice concurrently (different idempotency keys)",
        test_ids=["CA-02 race 2", "ID-013", "AC-INV-08"],
        expected_text="exactly one committed acceptance; B gets the privacy-safe invitation_unavailable",
        setup=user_sql(c1, "ca34.cc2.c1@example.test") + user_sql(a1, em) + customer_sql(c1, "cc2-c1")
        + invite_sql(c1, "cc2-c1", em, "cc2-tok"),
        a_actor=a1, a_sql=accept(inv(c1, "cc2-c1"), "cc2-tok", "cc2-k-a"),
        b_actor=a1, b_sql=accept(inv(c1, "cc2-c1"), "cc2-tok", "cc2-k-b"),
        a_expect="accepted", a_check=lambda r: r.get("code") == "accepted",
        b_expect="invitation_unavailable", b_check=lambda r, ra: r == {"code": "invitation_unavailable"},
        final=[
            ("one profile, one mapping, one relationship",
             f"SELECT (SELECT count(*) FROM public.athlete_profiles WHERE user_id = '{a1}') = 1 "
             f"AND (SELECT count(*) FROM public.coach_customer_athlete_mappings WHERE coach_user_id = '{c1}') = 1 "
             f"AND (SELECT count(*) FROM public.coach_athlete_relationships WHERE coach_user_id = '{c1}') = 1"),
            ("one completed receipt (the loser claimed none)",
             f"SELECT count(*) = 1 FROM public.operation_idempotency WHERE actor_user_id = '{a1}'"),
        ]))

    # C3: the same invitation accepted twice concurrently with the SAME key (ID-028 under concurrency).
    n = 3; c1, a1 = uid(n, "c1"), uid(n, "a1"); em = "ca34.cc3.a1@example.test"
    out.append(dict(
        num=n, id="C3", title="Same invitation accepted twice concurrently with the same idempotency key",
        test_ids=["ID-028", "IDEM-001", "CA-02 race 2"],
        expected_text="A accepted; B replays the same logical outcome (accepted, same relationship_id); no duplicates",
        setup=user_sql(c1, "ca34.cc3.c1@example.test") + user_sql(a1, em) + customer_sql(c1, "cc3-c1")
        + invite_sql(c1, "cc3-c1", em, "cc3-tok"),
        a_actor=a1, a_sql=accept(inv(c1, "cc3-c1"), "cc3-tok", "cc3-k"),
        b_actor=a1, b_sql=accept(inv(c1, "cc3-c1"), "cc3-tok", "cc3-k"),
        a_expect="accepted", a_check=lambda r: r.get("code") == "accepted",
        b_expect="accepted replay with the same relationship_id",
        b_check=lambda r, ra: (r.get("code") == "accepted" and r.get("replayed") is True
                               and r.get("relationship_id") == ra.get("relationship_id")),
        final=[
            ("one profile, mapping, relationship, in-app outbox intent and receipt",
             f"SELECT (SELECT count(*) FROM public.athlete_profiles WHERE user_id = '{a1}') = 1 "
             f"AND (SELECT count(*) FROM public.coach_customer_athlete_mappings WHERE coach_user_id = '{c1}') = 1 "
             f"AND (SELECT count(*) FROM public.notification_outbox o JOIN public.coach_athlete_relationships r ON r.id = o.resource_id "
             f"WHERE r.coach_user_id = '{c1}' AND o.channel = 'in_app' AND o.template_key = 'coach_athlete_invitation_accepted') = 1"),
            ("one relationship and one receipt",
             f"SELECT (SELECT count(*) FROM public.coach_athlete_relationships WHERE coach_user_id = '{c1}') = 1 "
             f"AND (SELECT count(*) FROM public.operation_idempotency WHERE actor_user_id = '{a1}') = 1"),
        ]))

    # C4: different-email invitations for the same Auth user, email changes mid-flight (ID-024, INV-019).
    n = 4; c1, c2, a1 = uid(n, "c1"), uid(n, "c2"), uid(n, "a1")
    ex, ey = "ca34.cc4.x@example.test", "ca34.cc4.y@example.test"
    out.append(dict(
        num=n, id="C4", title="Different-email acceptances by the same Auth user serialize on the Auth-user lock",
        test_ids=["ID-024", "INV-019", "AC-INV-09"],
        expected_text="A accepted (email X); Auth email changes to Y; B (email Y) waits on the Auth-user lock and gets active_relationship_exists",
        setup=user_sql(c1, "ca34.cc4.c1@example.test") + user_sql(c2, "ca34.cc4.c2@example.test") + user_sql(a1, ex)
        + customer_sql(c1, "cc4-c1") + customer_sql(c2, "cc4-c2")
        + invite_sql(c1, "cc4-c1", ex, "cc4-tok-x") + invite_sql(c2, "cc4-c2", ey, "cc4-tok-y"),
        a_actor=a1, a_sql=accept(inv(c1, "cc4-c1"), "cc4-tok-x", "cc4-k-a"),
        between=f"UPDATE auth.users SET email = '{ey}' WHERE id = '{a1}';",
        between_text="committed Auth email change X -> Y in a third session while A was parked",
        b_actor=a1, b_sql=accept(inv(c2, "cc4-c2"), "cc4-tok-y", "cc4-k-b"),
        a_expect="accepted", a_check=lambda r: r.get("code") == "accepted",
        b_expect="active_relationship_exists", b_check=lambda r, ra: r.get("code") == "active_relationship_exists",
        final=[
            ("at most one Active relationship for the Auth user",
             f"SELECT count(*) = 1 FROM public.coach_athlete_relationships r JOIN public.athlete_profiles p ON p.id = r.athlete_profile_id WHERE p.user_id = '{a1}' AND r.status = 'active'"),
            ("one profile; Y-group Invalidated(active_relationship_exists)",
             f"SELECT (SELECT count(*) FROM public.athlete_profiles WHERE user_id = '{a1}') = 1 "
             f"AND (SELECT status || ':' || invalidated_reason FROM public.coach_athlete_invitations WHERE coach_user_id = '{c2}') = 'invalidated:active_relationship_exists'"),
        ]))

    # C5: concurrent invitation creation for the same Coach/Customer (ID-025).
    n = 5; c1 = uid(n, "c1"); em = "ca34.cc5.r@example.test"
    out.append(dict(
        num=n, id="C5", title="Concurrent invitation creation for the same Coach/Customer",
        test_ids=["ID-025", "INV-009", "AC-INV-02"],
        expected_text="A created; B waits and returns existing_pending with A's invitation; exactly one Pending",
        setup=user_sql(c1, "ca34.cc5.c1@example.test") + customer_sql(c1, "cc5-c1"),
        a_actor=c1, a_sql=rpc(f"public.create_coach_athlete_invitation('cc5-c1', '{em}', NULL, 'cc5-k-a')"),
        b_actor=c1, b_sql=rpc(f"public.create_coach_athlete_invitation('cc5-c1', '{em}', NULL, 'cc5-k-b')"),
        a_expect="created", a_check=lambda r: r.get("code") == "created",
        b_expect="existing_pending (same invitation)",
        b_check=lambda r, ra: r.get("code") == "existing_pending" and r.get("invitation_id") == ra.get("invitation_id"),
        final=[
            ("exactly one invitation and one outbox delivery for the Coach/Customer",
             f"SELECT (SELECT count(*) FROM public.coach_athlete_invitations WHERE coach_user_id = '{c1}') = 1 "
             f"AND (SELECT count(*) FROM public.notification_outbox o JOIN public.coach_athlete_invitations i ON i.id = o.resource_id WHERE i.coach_user_id = '{c1}') = 1"),
        ]))

    # C6: invitation creation racing acceptance for the same normalized email (INV-020).
    n = 6; c1, c2, a1 = uid(n, "c1"), uid(n, "c2"), uid(n, "a1"); em = "ca34.cc6.a1@example.test"
    out.append(dict(
        num=n, id="C6", title="New same-email invitation (uncommitted) racing a verified acceptance",
        test_ids=["INV-020", "INV-008", "PD-UX-04"],
        expected_text="A (Coach 2 create) commits first; B (accept Coach 1) waits on the email lock, accepts and Invalidates the new invitation",
        setup=user_sql(c1, "ca34.cc6.c1@example.test") + user_sql(c2, "ca34.cc6.c2@example.test") + user_sql(a1, em)
        + customer_sql(c1, "cc6-c1") + customer_sql(c2, "cc6-c2") + invite_sql(c1, "cc6-c1", em, "cc6-tok"),
        a_actor=c2, a_sql=rpc(f"public.create_coach_athlete_invitation('cc6-c2', '{em}', NULL, 'cc6-k-a')"),
        b_actor=a1, b_sql=accept(inv(c1, "cc6-c1"), "cc6-tok", "cc6-k-b"),
        a_expect="created", a_check=lambda r: r.get("code") == "created",
        b_expect="accepted", b_check=lambda r, ra: r.get("code") == "accepted",
        final=[
            ("no same-email Pending invitation survives the winning acceptance",
             f"SELECT NOT EXISTS (SELECT 1 FROM public.coach_athlete_invitations WHERE recipient_email_normalized = '{em}' AND status = 'pending') "
             f"AND (SELECT status || ':' || invalidated_reason FROM public.coach_athlete_invitations WHERE coach_user_id = '{c2}') = 'invalidated:active_relationship_exists'"),
        ]))

    # C7/C8: Customer soft delete vs acceptance in both commit orders (ID-031, INV-022).
    for n, first in ((7, "delete"), (8, "accept")):
        c1, a1 = uid(n, "c1"), uid(n, "a1"); em = f"ca34.cc{n}.a1@example.test"; cid = f"cc{n}-c1"
        delete_sql = ("WITH u AS (UPDATE public.coach_entities SET deleted = true "
                      f"WHERE user_id = '{c1}' AND type = 'customer' AND id = '{cid}' RETURNING 1) "
                      "SELECT 'result|' || json_build_object('updated', count(*))::text FROM u;")
        acc = accept(inv(c1, cid), f"cc{n}-tok", f"cc{n}-k")
        common = dict(setup=user_sql(c1, f"ca34.cc{n}.c1@example.test") + user_sql(a1, em)
                      + customer_sql(c1, cid) + invite_sql(c1, cid, em, f"cc{n}-tok"))
        if first == "delete":
            out.append(dict(
                num=n, id="C7", title="Customer soft delete commits before a concurrent acceptance",
                test_ids=["ID-031", "INV-022", "ID-017", "AC-INV-05"],
                expected_text="A soft-deletes (holds the Customer row); B acceptance waits on the row lock, then customer_unavailable with no identity writes",
                a_actor=c1, a_sql=delete_sql, b_actor=a1, b_sql=acc,
                a_expect="1 row updated", a_check=lambda r: r.get("updated") == 1,
                b_expect="customer_unavailable", b_check=lambda r, ra: r.get("code") == "customer_unavailable",
                final=[
                    ("invitation Invalidated(customer_unavailable); no profile, mapping or relationship",
                     f"SELECT (SELECT status || ':' || invalidated_reason FROM public.coach_athlete_invitations WHERE coach_user_id = '{c1}') = 'invalidated:customer_unavailable' "
                     f"AND NOT EXISTS (SELECT 1 FROM public.athlete_profiles WHERE user_id = '{a1}') "
                     f"AND NOT EXISTS (SELECT 1 FROM public.coach_customer_athlete_mappings WHERE coach_user_id = '{c1}') "
                     f"AND NOT EXISTS (SELECT 1 FROM public.coach_athlete_relationships WHERE coach_user_id = '{c1}')"),
                ], **common))
        else:
            out.append(dict(
                num=n, id="C8", title="Acceptance commits before a concurrent Customer soft delete",
                test_ids=["ID-031", "AC-INV-05"],
                expected_text="A accepts (holds the Customer row); B soft delete waits, then succeeds; relationship and mapping are not cascaded",
                a_actor=a1, a_sql=acc, b_actor=c1, b_sql=delete_sql,
                a_expect="accepted", a_check=lambda r: r.get("code") == "accepted",
                b_expect="1 row updated", b_check=lambda r, ra: r.get("updated") == 1,
                final=[
                    ("relationship Active and mapping kept after the later delete",
                     f"SELECT (SELECT count(*) FROM public.coach_athlete_relationships WHERE coach_user_id = '{c1}' AND status = 'active') = 1 "
                     f"AND (SELECT count(*) FROM public.coach_customer_athlete_mappings WHERE coach_user_id = '{c1}' AND archived_at IS NULL) = 1 "
                     f"AND (SELECT deleted FROM public.coach_entities WHERE user_id = '{c1}' AND id = '{cid}')"),
                ], **common))

    # C9: competing reactivation of two archived mappings for the same Coach/Athlete (ID-032).
    n = 9; c1, a1 = uid(n, "c1"), uid(n, "a1")
    m = lambda cid: mapping(c1, cid)
    out.append(dict(
        num=n, id="C9", title="Competing reactivation of two archived mappings for the same Coach/Athlete",
        test_ids=["ID-032", "AC-MAP-02", "CA-02 race 4"],
        expected_text="A reactivates mapping 1; B waits and gets active_mapping_exists; one non-archived mapping",
        setup=user_sql(c1, "ca34.cc9.c1@example.test") + user_sql(a1, "ca34.cc9.a1@example.test")
        + customer_sql(c1, "cc9-1") + customer_sql(c1, "cc9-2")
        + f"INSERT INTO public.athlete_profiles (user_id) VALUES ('{a1}');"
        + "INSERT INTO public.coach_customer_athlete_mappings (coach_user_id, customer_id, athlete_profile_id, archived_at, archived_by) "
        + f"SELECT '{c1}', c, p.id, now(), '{c1}' FROM public.athlete_profiles p, unnest(ARRAY['cc9-1','cc9-2']) c WHERE p.user_id = '{a1}';",
        a_actor=c1, a_sql=rpc(f"public.reactivate_coach_customer_athlete_mapping({m('cc9-1')}, 'cc9-k-a')"),
        b_actor=c1, b_sql=rpc(f"public.reactivate_coach_customer_athlete_mapping({m('cc9-2')}, 'cc9-k-b')"),
        a_expect="reactivated", a_check=lambda r: r.get("code") == "reactivated",
        b_expect="active_mapping_exists", b_check=lambda r, ra: r.get("code") == "active_mapping_exists",
        final=[
            ("exactly one non-archived mapping for the Coach/Athlete, two rows total",
             f"SELECT (SELECT count(*) FROM public.coach_customer_athlete_mappings WHERE coach_user_id = '{c1}' AND archived_at IS NULL) = 1 "
             f"AND (SELECT count(*) FROM public.coach_customer_athlete_mappings WHERE coach_user_id = '{c1}') = 2"),
        ]))

    # C10/C11: block vs acceptance in both orders (ID-037, AC-BLOCK-04).
    for n, first in ((10, "block"), (11, "accept")):
        c1, a1 = uid(n, "c1"), uid(n, "a1"); em = f"ca34.cc{n:x}.a1@example.test"
        setup = (user_sql(c1, f"ca34.cc{n:x}.c1@example.test") + user_sql(a1, em)
                 + f"INSERT INTO public.athlete_profiles (user_id) VALUES ('{a1}');"
                 + customer_sql(c1, f"cc{n}-1") + customer_sql(c1, f"cc{n}-2")
                 + invite_sql(c1, f"cc{n}-1", em, f"cc{n}-tok-1") + invite_sql(c1, f"cc{n}-2", em, f"cc{n}-tok-2"))
        blk = rpc(f"public.block_coach({inv(c1, f'cc{n}-1')}, 'cc{n}-k-block')")
        acc = accept(inv(c1, f"cc{n}-2"), f"cc{n}-tok-2", f"cc{n}-k-accept")
        if first == "block":
            out.append(dict(
                num=n, id="C10", title="Block commits before a concurrent acceptance of the same Coach",
                test_ids=["ID-037", "AC-BLOCK-04", "ID-036"],
                expected_text="A blocks; B acceptance waits, then invitation_unavailable; no relationship after a committed block",
                setup=setup, a_actor=a1, a_sql=blk, b_actor=a1, b_sql=acc,
                a_expect="blocked", a_check=lambda r: r.get("code") == "blocked",
                b_expect="invitation_unavailable", b_check=lambda r, ra: r.get("code") == "invitation_unavailable",
                final=[
                    ("one block row; no mapping or relationship; both invitations Invalidated(coach_blocked)",
                     f"SELECT (SELECT count(*) FROM public.athlete_coach_blocks WHERE coach_user_id = '{c1}') = 1 "
                     f"AND NOT EXISTS (SELECT 1 FROM public.coach_athlete_relationships WHERE coach_user_id = '{c1}') "
                     f"AND NOT EXISTS (SELECT 1 FROM public.coach_customer_athlete_mappings WHERE coach_user_id = '{c1}') "
                     f"AND (SELECT bool_and(status = 'invalidated' AND invalidated_reason = 'coach_blocked') FROM public.coach_athlete_invitations WHERE coach_user_id = '{c1}')"),
                ]))
        else:
            out.append(dict(
                num=n, id="C11", title="Acceptance commits before a concurrent block of the same Coach",
                test_ids=["ID-037", "AC-BLOCK-04", "INV-013"],
                expected_text="A accepts; B block waits, then block_unavailable; the Active relationship is not revoked",
                setup=setup, a_actor=a1, a_sql=acc, b_actor=a1, b_sql=blk,
                a_expect="accepted", a_check=lambda r: r.get("code") == "accepted",
                b_expect="block_unavailable", b_check=lambda r, ra: r.get("code") == "block_unavailable",
                final=[
                    ("relationship Active; no block row",
                     f"SELECT (SELECT count(*) FROM public.coach_athlete_relationships WHERE coach_user_id = '{c1}' AND status = 'active') = 1 "
                     f"AND NOT EXISTS (SELECT 1 FROM public.athlete_coach_blocks WHERE coach_user_id = '{c1}')"),
                ]))

    # C12: the same block request sent twice concurrently with the same key (D-1, IDEM-001).
    n = 12; c1, a1 = uid(n, "c1"), uid(n, "a1"); em = "ca34.ccc.a1@example.test"
    blk = rpc(f"public.block_coach({inv(c1, 'cc12-1')}, 'cc12-k')")
    out.append(dict(
        num=n, id="C12", title="Same block request sent twice concurrently with the same idempotency key",
        test_ids=["ID-028", "IDEM-001", "ID-039"],
        expected_text="A blocked; B waits and replays blocked; exactly one block row, one receipt, one audit event",
        setup=user_sql(c1, "ca34.ccc.c1@example.test") + user_sql(a1, em)
        + f"INSERT INTO public.athlete_profiles (user_id) VALUES ('{a1}');"
        + customer_sql(c1, "cc12-1") + invite_sql(c1, "cc12-1", em, "cc12-tok"),
        a_actor=a1, a_sql=blk, b_actor=a1, b_sql=blk,
        a_expect="blocked", a_check=lambda r: r.get("code") == "blocked",
        b_expect="blocked replay", b_check=lambda r, ra: r.get("code") == "blocked" and r.get("replayed") is True,
        final=[
            ("one block row, one receipt and one block audit event",
             f"SELECT (SELECT count(*) FROM public.athlete_coach_blocks WHERE coach_user_id = '{c1}') = 1 "
             f"AND (SELECT count(*) FROM public.operation_idempotency WHERE actor_user_id = '{a1}') = 1 "
             f"AND (SELECT count(*) FROM public.coach_athlete_audit_events WHERE actor_user_id = '{a1}' AND event_type = 'coach_blocked') = 1"),
        ]))
    return out


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--db-url", required=True)
    ap.add_argument("--out", required=True, type=Path)
    ap.add_argument("--log", required=True, type=Path)
    ap.add_argument("--commit-sha", default=os.environ.get("RTI02_COMMIT_SHA", ""))
    ap.add_argument("--pr-head-sha", default=os.environ.get("RTI02_PR_HEAD_SHA", ""))
    args = ap.parse_args()
    started = utc_now()
    log_lines: list[str] = []
    db = Db(args.db_url, log_lines.append)
    payload: dict = {
        "suite_id": "CA34-CONCURRENCY", "suite_kind": "independent-sessions",
        "source_file": "scripts/rti-02/ca34-concurrency.py",
        "source_sha256": hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
        "commit_sha": args.commit_sha, "pr_head_sha": args.pr_head_sha, "started_at": started,
    }
    try:
        payload["runtime"] = {
            "postgres_server_version": db.query("SHOW server_version"),
            "postgres_server_version_num": db.query("SHOW server_version_num"),
        }
    except Exception as exc:  # noqa: BLE001
        payload.update(status="Not Run", reason=f"database unavailable: {exc}", tests=[], planned=0,
                       executed=0, passed=0, failed=0, covered_test_ids=[], finished_at=utc_now())
        args.out.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")
        args.log.write_text(f"CA34-CONCURRENCY Not Run: {exc}\n", encoding="utf-8")
        return 1
    plan = scenarios()
    results = []
    with tempfile.TemporaryDirectory() as tmp:
        for i, sc in enumerate(plan):
            res = run_scenario(db, sc, i, Path(tmp))
            results.append(res)
            log_lines.append(f"{res['scenario_id']} {res['status']}: {res['title']}")
            for c in res.get("checks", []):
                log_lines.append(f"  {'ok' if c['ok'] else 'NOT OK'} - {c['name']}: {json.dumps(c['detail'], default=str)}")
            if res.get("reason"):
                log_lines.append(f"  reason: {res['reason']}")
    statuses = [r["status"] for r in results]
    status = ("Pass" if statuses and all(s == "Pass" for s in statuses)
              else "Fail" if "Fail" in statuses else "Blocked")
    payload.update(
        status=status, planned=len(plan), executed=len(results),
        passed=statuses.count("Pass"), failed=len(results) - statuses.count("Pass"),
        tests=[{"n": i + 1, "id": r["scenario_id"], "ok": r["status"] == "Pass", "status": r["status"],
                "description": r["title"], "test_ids": r["test_ids"]} for i, r in enumerate(results)],
        covered_test_ids=sorted({t for r in results for t in r["test_ids"]}),
        scenarios=results, finished_at=utc_now(), evidence_log=args.log.name,
    )
    args.out.write_text(json.dumps(payload, indent=2, default=str) + "\n", encoding="utf-8")
    args.log.write_text("\n".join(log_lines) + "\n", encoding="utf-8")
    print("\n".join(log_lines))
    print(f"CA34-CONCURRENCY {status}: {payload['passed']}/{payload['planned']} scenarios passed")
    return 0 if status == "Pass" else 1


if __name__ == "__main__":
    sys.exit(main())
