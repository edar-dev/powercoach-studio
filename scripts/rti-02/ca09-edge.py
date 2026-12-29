#!/usr/bin/env python3
"""CA09-EDGE: the real Edge Function on the pinned local Edge runtime.

HTTP goes through the local gateway. Coach and athlete sessions are issued by the local
GoTrue service and used through PostgREST. Disposable loopback stack only; nothing is
deployed and no scheduler is involved.
"""
from __future__ import annotations

import argparse
import secrets
import subprocess
import sys
import threading
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ca09_common import invoke_worker, run_scenarios  # noqa: E402
from final_verification_common import (  # noqa: E402
    Db, cleanup_users, http, local_status, q, remember, wait_for,
)

PATTERN = "ca09.edge.%@example.test"
APPROVED_TIMEOUT = 45.0


class Suite:
    def __init__(self, args):
        self.db = Db(args.db_url)
        status = local_status(args.runtime_root, args.cli)
        self.api = status["API_URL"]
        self.anon = status["ANON_KEY"]
        self.service = status["SERVICE_ROLE_KEY"]
        self.users: dict[str, dict] = {}
        self.seq = 0
        self.holder: subprocess.Popen | None = None

    # --- fixtures ----------------------------------------------------------
    def cleanup(self):
        if self.holder:
            self.holder.kill()
            self.holder.wait()
            self.holder = None
        cleanup_users(self.db, PATTERN)
        if self.db.sql("SELECT count(*) FROM public.notification_outbox WHERE channel <> 'email';") != "0":
            raise RuntimeError("in-app queue is not empty; claims are global")

    def setup(self):
        self.cleanup()
        self.users = {}
        for label in ("coach", "athlete"):
            email = f"ca09.edge.{label}.{secrets.token_hex(4)}@example.test"
            status, value = http(self.api, "POST", "/auth/v1/signup",
                                 {"email": email, "password": remember("Ca09-" + secrets.token_urlsafe(16))}, key=self.anon)
            if status != 200:
                raise RuntimeError(f"local signup failed: HTTP {status}")
            self.users[label] = {"id": value["user"]["id"], "email": email, "token": value["access_token"]}

    def rpc(self, user: str | None, name: str, body: dict | None = None):
        token = self.users[user]["token"] if user else self.anon
        return http(self.api, "POST", "/rest/v1/rpc/" + name, body or {}, token=token, key=self.anon)

    def ok(self, user: str, name: str, body: dict | None = None):
        status, value = self.rpc(user, name, body)
        if status != 200:
            raise RuntimeError(f"{name}: HTTP {status} {value}")
        return value

    def invite(self) -> str:
        self.seq += 1
        cid = f"ca09-edge-{self.seq}"
        self.db.sql("INSERT INTO public.coach_entities (user_id,type,id,scope_id,payload,deleted) VALUES "
                    f"({q(self.users['coach']['id'])},'customer','{cid}','','{{\"isArchived\":false}}',false);")
        value = self.ok("coach", "create_coach_athlete_invitation", {
            "p_customer_id": cid, "p_recipient_email": self.users["athlete"]["email"], "p_message": None,
            "p_idempotency_key": cid})
        if value["code"] != "created":
            raise RuntimeError(f"create: {value}")
        return value["invitation_id"]

    def invite_many(self, count: int):
        """Bulk precondition rows; the lifecycle trigger still produces every event."""
        self.db.sql(
            "INSERT INTO public.coach_athlete_invitations (coach_user_id,customer_id,recipient_email,token_hash) "
            f"SELECT {q(self.users['coach']['id'])}, 'ca09-edge-bulk-' || i, {q(self.users['athlete']['email'])}, "
            f"pg_catalog.sha256(convert_to('ca09-edge-' || i || clock_timestamp()::text,'UTF8')) FROM generate_series(1,{count}) i;")

    def token(self, invitation: str) -> str:
        return remember(self.db.sql(
            "SELECT extensions.pgp_sym_decrypt(secret_payload_ciphertext,"
            "(SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name='coach_athlete_outbox_v1')) "
            f"FROM public.notification_outbox WHERE resource_id={q(invitation)} AND secret_payload_ciphertext IS NOT NULL LIMIT 1;"))

    def run(self):
        return invoke_worker(self.api, self.service)

    def queue(self) -> dict:
        return self.db.json("SELECT COALESCE(json_object_agg(status,n),'{}') FROM (SELECT status,count(*) AS n "
                            "FROM public.notification_outbox WHERE channel='in_app' GROUP BY status) x")

    def inbox(self, user: str):
        return self.ok(user, "list_my_in_app_notifications")

    # --- scenarios ---------------------------------------------------------
    def e1(self, check):
        self.invite()
        check("GET is refused", invoke_worker(self.api, self.service, "GET")[0] == 405)
        probes = {"no credential": None, "anon key": self.anon, "Coach session": self.users["coach"]["token"],
                  "malformed token": "not-a-jwt", "altered service key": self.service[:-4] + "AAAA"}
        for name, token in probes.items():
            status, _ = invoke_worker(self.api, token)
            check(f"{name} is refused", status in (401, 403), status)
        check("refused calls claimed nothing", self.queue() == {"pending": 1}, self.queue())

    def e2(self, check):
        invs = {k: self.invite() for k in ("created", "revoked", "rejected", "accepted", "expired")}
        status, summary = self.run()
        check("five created events are delivered", status == 200 and summary["claimed"] == summary["delivered"] == 5, summary)
        self.ok("coach", "revoke_coach_athlete_invitation", {"p_invitation_id": invs["revoked"], "p_idempotency_key": "e2-1"})
        self.ok("athlete", "reject_coach_athlete_invitation", {"p_invitation_id": invs["rejected"], "p_idempotency_key": "e2-2"})
        # The immutable-field guard forbids aging a row, so replace it with an older one.
        self.db.sql(f"DELETE FROM public.in_app_notifications WHERE resource_id={q(invs['expired'])};"
                    f"DELETE FROM public.coach_athlete_invitations WHERE id={q(invs['expired'])};"
                    "INSERT INTO public.coach_athlete_invitations (id,coach_user_id,customer_id,recipient_email,token_hash,created_at,expires_at) "
                    f"SELECT {q(invs['expired'])},{q(self.users['coach']['id'])},'ca09-edge-expired',{q(self.users['athlete']['email'])},"
                    "pg_catalog.sha256('ca09-edge-expired'::bytea),t,t+interval '7 days' FROM (SELECT now()-interval '8 days' AS t) x;")
        status, summary = self.run()
        check("the run sweeps expiry and delivers expired, revoked and rejected",
              status == 200 and summary["expired_invitations"] == 1 and summary["delivered"] == 3, summary)
        accepted = self.ok("athlete", "accept_coach_athlete_invitation", {
            "p_invitation_id": invs["accepted"], "p_raw_token": self.token(invs["accepted"]), "p_idempotency_key": "e2-3"})
        status, summary = self.run()
        check("acceptance is delivered", accepted["code"] == "accepted" and summary["delivered"] == 1, summary)
        actions = lambda user: sorted(n["presentation"]["action"] for n in self.inbox(user))
        check("the Coach inbox holds accepted, expired and rejected", actions("coach") == ["accepted", "expired", "rejected"], actions("coach"))
        check("the athlete inbox holds the created and revoked events",
              actions("athlete") == ["created"] * 4 + ["revoked"], actions("athlete"))
        note = next(n for n in self.inbox("coach") if n["presentation"]["action"] == "accepted")
        opened = self.ok("coach", "open_my_in_app_notification", {"p_notification_id": note["notification_id"]})
        check("the Coach opens the active relationship", opened["code"] == "opened" and opened["resource"] == {"status": "active"}, opened)
        foreign = self.ok("athlete", "open_my_in_app_notification", {"p_notification_id": note["notification_id"]})
        check("the athlete cannot open the Coach notification", foreign == {"code": "notification_unavailable"}, foreign)
        read = self.ok("coach", "mark_my_in_app_notification_read", {"p_notification_id": note["notification_id"]})
        check("the Coach marks it read", read["code"] == "read" and read["read_at"] is not None, read)
        page = self.ok("athlete", "list_my_in_app_notifications", {"p_page_size": 2})
        rest = self.ok("athlete", "list_my_in_app_notifications", {
            "p_page_size": 100, "p_cursor_created_at": page[-1]["created_at"], "p_cursor_id": page[-1]["notification_id"]})
        ids = [n["notification_id"] for n in page + rest]
        check("the keyset cursor survives JSON round-trips", ids == [n["notification_id"] for n in self.inbox("athlete")] and len(ids) == 5)

    def e3(self, check):
        self.invite()
        self.run()
        for table in ("notification_outbox", "in_app_notifications"):
            for name, token in (("service credential", self.service), ("Coach session", self.users["coach"]["token"])):
                for method, path in (("GET", f"/rest/v1/{table}?select=id"), ("DELETE", f"/rest/v1/{table}?id=not.is.null")):
                    status, value = http(self.api, method, path, token=token, key=self.anon)
                    check(f"{name} {method} {table} is denied", status in (401, 403) and value.get("code") == "42501", [status, value])
        for name in ("claim_notification_outbox", "sweep_expired_coach_athlete_invitations"):
            status, value = self.rpc("coach", name, {"p_worker_id": "x"} if name.startswith("claim") else {})
            check(f"a Coach session cannot call {name}", status in (401, 403) and value.get("code") == "42501", [status, value])
        for name in ("list_my_in_app_notifications", "open_my_in_app_notification", "mark_my_in_app_notification_read"):
            status, value = self.rpc(None, name, {} if name.startswith("list") else {"p_notification_id": self.users["coach"]["id"]})
            check(f"anonymous {name} is denied", status in (401, 403) and value.get("code") == "42501", [status, value])

    def e4(self, check):
        self.invite_many(30)
        first, second = self.run()[1], self.run()[1]
        check("one invocation processes at most 25 events", first["claimed"] == first["delivered"] == 25, first)
        check("the next invocation processes the rest", second["claimed"] == second["delivered"] == 5, second)

    def e5(self, check):
        self.invite_many(60)
        results: list = []
        threads = [threading.Thread(target=lambda: results.append(self.run())) for _ in range(4)]
        for t in threads:
            t.start()
        for t in threads:
            t.join(75)
        check("four overlapping invocations succeed", [r[0] for r in results] == [200] * 4, results)
        check("together they deliver 60 events once", sum(r[1]["delivered"] for r in results) == 60
              and sum(r[1]["duplicate"] + r[1]["lease_lost"] for r in results) == 0, [r[1] for r in results])
        check("60 notifications exist", self.db.sql(
            f"SELECT count(*) || ':' || count(DISTINCT resource_id) FROM public.in_app_notifications WHERE recipient_user_id={q(self.users['athlete']['id'])};") == "60:60")

    def hold_inbox(self, check):
        """Blocks inbox inserts from another session, so deliveries hang on a real lock."""
        self.holder = subprocess.Popen(["psql", self.db.url, "-X", "-q", "-At"], stdin=subprocess.PIPE,
                                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, text=True)
        self.holder.stdin.write("BEGIN; LOCK TABLE public.in_app_notifications IN SHARE ROW EXCLUSIVE MODE;\n")
        self.holder.stdin.flush()
        check("a separate session blocks inbox inserts", wait_for(lambda: self.db.sql(
            "SELECT count(*) FROM pg_locks WHERE relation='public.in_app_notifications'::regclass "
            "AND mode='ShareRowExclusiveLock' AND granted;") == "1", 10))

    def release_inbox(self):
        self.holder.kill()
        self.holder.wait()
        self.holder = None

    def leases(self) -> dict:
        return self.db.json("SELECT COALESCE(json_object_agg(id,lease_token),'{}') FROM public.notification_outbox "
                            "WHERE channel='in_app' AND status='claimed' AND lease_expires_at > clock_timestamp()")

    def e6(self, check):
        # The platform sets statement_timeout=8s on the API login role, so one hung delivery
        # cannot consume the 45 second budget. Eight of them can.
        count = 8
        self.invite_many(count)
        self.hold_inbox(check)
        started = time.monotonic()
        status, summary = self.run()
        elapsed = time.monotonic() - started
        check("the runtime lets the function reach its own 45 second limit", APPROVED_TIMEOUT <= elapsed < 55, round(elapsed, 2))
        check("the run reports a timeout", status == 503 and summary["timed_out"] is True, summary)
        check("hung deliveries were ended by the database and scheduled for retry", summary["retry_scheduled"] >= 1, summary)
        check("every claimed event is either rescheduled or left to its lease",
              summary["delivered"] == 0 and summary["unprocessed"] >= 1
              and summary["retry_scheduled"] + summary["unprocessed"] == count, summary)
        held = self.leases()
        check("unprocessed events keep a live lease", len(held) == summary["unprocessed"], held)
        # The aborted request may still run in the database until its statement timeout.
        check("the aborted delivery ends on its own", wait_for(lambda: self.db.sql(
            "SELECT count(*) FROM pg_stat_activity WHERE pid <> pg_backend_pid() AND state='active' "
            "AND query ILIKE '%deliver_notification_outbox%';") == "0", 10))
        self.release_inbox()
        self.run()
        check("an overlapping run does not take a live lease",
              time.monotonic() - started < 58 and self.leases() == held, round(time.monotonic() - started, 2))
        time.sleep(max(0, 60.5 - (time.monotonic() - started)))
        done = wait_for(lambda: self.run()[0] == 200 and self.queue() == {"sent": count}, 60, 1)
        check("after the 60 second lease later runs reclaim and deliver everything", done, self.queue())
        attempts = self.db.sql("SELECT string_agg(DISTINCT attempt_count::text, ',') FROM public.notification_outbox WHERE channel='in_app';")
        check("each event needed exactly two attempts", attempts == "2", attempts)
        check("one notification per event", self.db.sql(
            "SELECT count(*) || ':' || count(DISTINCT event_id) FROM public.in_app_notifications "
            f"WHERE recipient_user_id={q(self.users['athlete']['id'])};") == f"{count}:{count}")


SCENARIOS = [
    ("E1", "Only the server credential can invoke the worker", "e1", ["CA09-T12"]),
    ("E2", "Five lifecycle events through GoTrue, PostgREST and the Edge Function", "e2",
     ["CA09-T01", "CA09-T03", "CA09-T12", "CA09-T14", "NOT-001"]),
    ("E3", "Direct table and worker RPC access is denied over HTTP", "e3", ["CA09-T12"]),
    ("E4", "Batch limit", "e4", ["CA09-T10"]),
    ("E5", "Overlapping invocations", "e5", ["CA09-T06", "CA09-T07", "OPS-002"]),
    ("E6", "45 second timeout, 60 second lease and recovery on the Edge runtime", "e6", ["CA09-T08", "CA09-T10", "OPS-001"]),
]


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--db-url", required=True)
    ap.add_argument("--runtime-root", required=True)
    ap.add_argument("--cli", required=True)
    ap.add_argument("--out", required=True, type=Path)
    ap.add_argument("--log", required=True, type=Path)
    args = ap.parse_args()
    suite = Suite(args)
    image = subprocess.run(["docker", "ps", "--filter", "name=supabase_edge_runtime_", "--format", "{{.Image}}"],
                           capture_output=True, text=True, timeout=30).stdout.strip()
    return run_scenarios(
        "CA09-EDGE", "edge-function-integration", "scripts/rti-02/ca09-edge.py", suite.db,
        [(sid, title, getattr(suite, method), ids) for sid, title, method, ids in SCENARIOS],
        suite.setup, suite.cleanup, args.out, args.log, {"edge_runtime_image": image})


if __name__ == "__main__":
    sys.exit(main())
