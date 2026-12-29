#!/usr/bin/env python3
"""CA09-CONCURRENCY: independent PostgreSQL sessions for the CA-09 worker.

Each session is a separate psql process with its own backend. Worker sessions run as
service_role and Coach/athlete sessions as authenticated, so the real grants apply.
Where a scenario depends on a lock wait, the wait is observed with pg_blocking_pids
before the holder commits; an unobserved overlap fails the scenario.
Disposable loopback database and synthetic users only.
"""
from __future__ import annotations

import argparse
import json
import os
import queue
import subprocess
import sys
import threading
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ca09_common import run_scenarios  # noqa: E402
from final_verification_common import Db, cleanup_users, q, wait_for  # noqa: E402

PATTERN = "ca09.cc.%@example.test"
COACH = "00000000-0000-4000-82c0-0000000000c1"
ATHLETE = "00000000-0000-4000-82c0-0000000000a1"
EMAIL = "ca09.cc.athlete@example.test"
SWEEP = "public.sweep_expired_coach_athlete_invitations()"


class Session:
    """One interactive psql backend. start() sends a statement without waiting."""

    def __init__(self, url: str, name: str, role: str, subject: str | None = None):
        env = dict(os.environ, PGAPPNAME=f"ca09-{name}")
        self.proc = subprocess.Popen(["psql", url, "-X", "-At", "-q"], stdin=subprocess.PIPE,
                                     stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, env=env)
        self.lines: queue.Queue = queue.Queue()
        threading.Thread(target=self._read, daemon=True).start()
        self.n = 0
        self.pid = int(self.run("SELECT pg_backend_pid();"))
        self.run(f"SET request.jwt.claim.sub = {q(subject or '')}; SET ROLE {role};")

    def _read(self):
        for line in self.proc.stdout:
            self.lines.put(line.rstrip("\n"))
        self.lines.put(None)

    def start(self, sql: str) -> None:
        self.n += 1
        self.proc.stdin.write(f"{sql}\n\\echo __done_{self.n}\n")
        self.proc.stdin.flush()

    def finish(self, timeout: float = 30) -> str:
        out = []
        deadline = time.monotonic() + timeout
        while True:
            line = self.lines.get(timeout=max(0.01, deadline - time.monotonic()))
            if line is None:
                raise RuntimeError("session ended: " + "\n".join(out))
            if line == f"__done_{self.n}":
                text = "\n".join(out)
                if "ERROR:" in text:
                    raise RuntimeError(text)
                return text
            out.append(line)

    def run(self, sql: str) -> str:
        self.start(sql)
        return self.finish()

    def call(self, expr: str):
        return json.loads(self.run(f"SELECT {expr};"))

    def close(self):
        self.proc.kill()
        self.proc.wait()


class Suite:
    def __init__(self, url: str):
        self.url = url
        self.db = Db(url)
        self.sessions: list[Session] = []
        self.seq = 0

    # --- fixtures ----------------------------------------------------------
    def reset(self):
        for s in self.sessions:
            s.close()
        self.sessions = []
        cleanup_users(self.db, PATTERN)
        if self.db.sql("SELECT count(*) FROM public.notification_outbox WHERE channel <> 'email';") != "0":
            raise RuntimeError("in-app queue is not empty; claims are global")

    def setup(self):
        self.reset()
        self.db.sql("".join(
            "INSERT INTO auth.users (instance_id,id,aud,role,email,encrypted_password,email_confirmed_at,created_at,"
            "updated_at,raw_app_meta_data,raw_user_meta_data,is_super_admin) VALUES "
            f"('00000000-0000-0000-0000-000000000000','{uid}','authenticated','authenticated','{email}',"
            "'local-only',now(),now(),now(),'{}','{}',false);"
            for uid, email in ((COACH, "ca09.cc.coach@example.test"), (ATHLETE, EMAIL))))

    def invite(self, count: int = 1, expired: bool = False) -> list[str]:
        """Direct precondition rows. The lifecycle trigger creates the in-app event."""
        ids = []
        age = "interval '8 days'" if expired else "interval '0'"
        for _ in range(count):
            self.seq += 1
            cid = f"cc09-{self.seq}"
            ids.append(self.db.sql(
                "INSERT INTO public.coach_entities (user_id,type,id,scope_id,payload,deleted) VALUES "
                f"('{COACH}','customer','{cid}','','{{\"isArchived\":false}}',false);"
                "INSERT INTO public.coach_athlete_invitations (coach_user_id,customer_id,recipient_email,token_hash,created_at,expires_at) "
                f"SELECT '{COACH}','{cid}','{EMAIL}',pg_catalog.sha256(convert_to('{cid}-token','UTF8')),t,t+interval '7 days' "
                f"FROM (SELECT now()-{age} AS t) x RETURNING id;"))
        return ids

    def token(self, invitation: str) -> str:
        return self.db.sql(f"SELECT customer_id || '-token' FROM public.coach_athlete_invitations WHERE id={q(invitation)};")

    def session(self, name: str, role: str = "service_role", subject: str | None = None) -> Session:
        s = Session(self.url, name, role, subject)
        self.sessions.append(s)
        return s

    def claim(self, s: Session, limit: int = 25):
        return s.call(f"public.claim_notification_outbox('cc-worker',{limit})")["events"]

    @staticmethod
    def deliver(event) -> str:
        return f"public.deliver_notification_outbox({q(event['outbox_id'])},{q(event['lease_token'])})"

    def blocked_by(self, waiter: Session, holder: Session) -> bool:
        return bool(wait_for(lambda: self.db.sql(
            f"SELECT {holder.pid} = ANY (pg_blocking_pids({waiter.pid}));") == "t", 10, 0.05))

    def events(self, resource: str, template: str, status: str | None = None) -> int:
        return int(self.db.sql(
            f"SELECT count(*) FROM public.notification_outbox WHERE resource_id={q(resource)} AND channel='in_app' "
            f"AND template_key='coach_athlete_invitation_{template}'" + (f" AND status={q(status)}" if status else "") + ";"))

    def inbox(self, resource: str, template: str) -> int:
        return int(self.db.sql(
            f"SELECT count(*) FROM public.in_app_notifications WHERE resource_id={q(resource)} "
            f"AND template_key='coach_athlete_invitation_{template}';"))

    def row(self, outbox_id: str):
        return self.db.obj("SELECT status,attempt_count,claimed_by,lease_token,last_error_code "
                           f"FROM public.notification_outbox WHERE id={q(outbox_id)}")

    # --- scenarios ---------------------------------------------------------
    def w1(self, check):
        self.invite(30)
        a, b = self.session("A"), self.session("B")
        a.run("BEGIN;")
        first = self.claim(a)
        second = self.claim(b)
        ids_a, ids_b = {e["outbox_id"] for e in first}, {e["outbox_id"] for e in second}
        check("A holds 25 rows in an open transaction", len(ids_a) == 25, len(ids_a))
        check("B claims the remaining 5 without waiting", len(ids_b) == 5, len(ids_b))
        check("no row is claimed twice", not ids_a & ids_b)
        a.run("COMMIT;")
        check("live leases are not claimable by a third pass", self.claim(self.session("C")) == [])

    def w2(self, check):
        inv = self.invite()[0]
        a, b = self.session("A"), self.session("B")
        old = self.claim(a)[0]
        self.db.sql(f"UPDATE public.notification_outbox SET lease_expires_at=clock_timestamp()+interval '1 second' WHERE id={q(old['outbox_id'])};")
        check("B cannot claim before the lease expires", self.claim(b) == [])
        new = wait_for(lambda: self.claim(b), 10, 0.2)
        check("B reclaims after real expiry with a fresh token",
              bool(new) and new[0]["outbox_id"] == old["outbox_id"] and new[0]["lease_token"] != old["lease_token"])
        before = self.row(old["outbox_id"])
        stale = [a.call(self.deliver(old)),
                 a.call(f"public.retry_notification_outbox({q(old['outbox_id'])},{q(old['lease_token'])},'delivery_error')"),
                 a.call(f"public.fail_notification_outbox({q(old['outbox_id'])},{q(old['lease_token'])},'invalid_payload')")]
        check("stale deliver, retry and fail are rejected", stale == [{"outcome": "lease_lost"}] * 3, stale)
        check("the rejected calls changed nothing", self.row(old["outbox_id"]) == before and self.inbox(inv, "created") == 0, before)
        check("B delivers", b.call(self.deliver(new[0])) == {"outcome": "delivered"} and self.inbox(inv, "created") == 1)

    def w3(self, check):
        inv = self.invite()[0]
        a, b = self.session("A"), self.session("B")
        old = self.claim(a)[0]
        self.db.sql(f"UPDATE public.notification_outbox SET lease_expires_at=clock_timestamp()-interval '1 second' WHERE id={q(old['outbox_id'])};")
        b.run("BEGIN;")
        new = self.claim(b)[0]
        a.start(f"SELECT {self.deliver(old)};")
        check("stale A waits on the row while B's reclaim is uncommitted", self.blocked_by(a, b))
        b.run("COMMIT;")
        check("A is fenced by the new token", json.loads(a.finish()) == {"outcome": "lease_lost"})
        check("B still owns the row and delivers once",
              b.call(self.deliver(new)) == {"outcome": "delivered"} and self.inbox(inv, "created") == 1)

    def w4(self, check):
        inv = self.invite()[0]
        a, holder = self.session("A"), self.session("H", "postgres")
        ev = self.claim(a)[0]
        self.db.sql(f"UPDATE public.notification_outbox SET lease_expires_at=clock_timestamp()+interval '2 seconds' WHERE id={q(ev['outbox_id'])};")
        holder.run(f"BEGIN; SELECT 1 FROM public.notification_outbox WHERE id={q(ev['outbox_id'])} FOR UPDATE;")
        a.start(f"SELECT {self.deliver(ev)};")
        check("delivery starts under a valid lease and waits", self.blocked_by(a, holder))
        time.sleep(2.5)
        holder.run("COMMIT;")
        check("a lease that expired during the lock wait is not honored", json.loads(a.finish()) == {"outcome": "lease_lost"})
        check("no notification was created", self.inbox(inv, "created") == 0)

    def w5(self, check):
        inv = self.invite()[0]
        w, coach = self.session("W"), self.session("coach", "authenticated", COACH)
        ev = self.claim(w)[0]
        coach.run("BEGIN;")
        revoked = coach.call(f"public.revoke_coach_athlete_invitation({q(inv)},'cc-w5')")
        w.start(f"SELECT {self.deliver(ev)};")
        check("delivery waits for the uncommitted revocation", revoked["code"] == "revoked" and self.blocked_by(w, coach))
        coach.run("COMMIT;")
        check("cancellation that commits first wins", json.loads(w.finish()) == {"outcome": "cancelled"})
        check("the event stays cancelled without a notification",
              self.row(ev["outbox_id"])["status"] == "cancelled" and self.inbox(inv, "created") == 0)
        check("the revoked event is pending", self.events(inv, "revoked", "pending") == 1)

    def w6(self, check):
        inv = self.invite()[0]
        w, coach = self.session("W"), self.session("coach", "authenticated", COACH)
        ev = self.claim(w)[0]
        w.run("BEGIN;")
        delivered = w.call(self.deliver(ev))
        coach.start(f"SELECT public.revoke_coach_athlete_invitation({q(inv)},'cc-w6');")
        check("revocation waits for the uncommitted delivery", delivered == {"outcome": "delivered"} and self.blocked_by(coach, w))
        w.run("COMMIT;")
        check("revocation then succeeds", json.loads(coach.finish())["code"] == "revoked")
        check("delivery that commits first stays sent with one notification",
              self.row(ev["outbox_id"])["status"] == "sent" and self.inbox(inv, "created") == 1)

    def w7(self, check):
        invs = self.invite(3, expired=True)
        a, b = self.session("A"), self.session("B")
        a.run("BEGIN;")
        first = a.call(SWEEP)
        second = b.call(SWEEP)
        check("the first sweep transitions all three", first == {"expired": 3}, first)
        check("an overlapping sweep skips without waiting", second == {"expired": 0}, second)
        a.run("COMMIT;")
        check("a later sweep is a no-op", b.call(SWEEP) == {"expired": 0})
        check("each invitation has exactly one expired event", [self.events(i, "expired") for i in invs] == [1, 1, 1])

    def w8(self, check):
        inv, inv2 = self.invite(2, expired=True)
        athlete, w = self.session("athlete", "authenticated", ATHLETE), self.session("W")
        accept = lambda i, key: f"public.accept_coach_athlete_invitation({q(i)},{q(self.token(i))},{q(key)})"
        athlete.run("BEGIN;")
        result = athlete.call(accept(inv, "cc-w8-a"))
        # Both invitations share the recipient lock, so the sweep skips both.
        swept = w.call(SWEEP)
        check("acceptance materializes expiry", result["code"] == "invitation_expired", result)
        check("the sweep does not wait for or repeat it", swept == {"expired": 0}, swept)
        athlete.run("COMMIT;")
        w.run("BEGIN;")
        swept = w.call(SWEEP)
        athlete.start(f"SELECT {accept(inv2, 'cc-w8-b')};")
        check("acceptance waits for an uncommitted sweep", swept == {"expired": 1} and self.blocked_by(athlete, w), swept)
        w.run("COMMIT;")
        result = json.loads(athlete.finish())
        check("the swept invitation is no longer acceptable", result == {"code": "invitation_unavailable"}, result)
        check("one expired event each in both orders", [self.events(inv, "expired"), self.events(inv2, "expired")] == [1, 1])

    def w9(self, check):
        inv = self.invite()[0]
        a, b = self.session("A"), self.session("B")
        ev = self.claim(a)[0]
        a.run("BEGIN;")
        first = a.call(self.deliver(ev))
        b.start(f"SELECT {self.deliver(ev)};")
        check("the duplicate call waits", first == {"outcome": "delivered"} and self.blocked_by(b, a))
        a.run("COMMIT;")
        check("the duplicate call is refused", json.loads(b.finish()) == {"outcome": "lease_lost"})
        check("one notification", self.inbox(inv, "created") == 1)

    def w10(self, check):
        invs = self.invite(120)
        workers = [self.session(f"P{i}") for i in range(4)]
        seen: list[tuple[int, str]] = []
        errors: list[str] = []
        lock = threading.Lock()

        def loop(n: int, s: Session):
            try:
                while True:
                    batch = self.claim(s, 10)
                    if not batch:
                        return
                    for event in batch:
                        outcome = s.call(self.deliver(event))["outcome"]
                        with lock:
                            seen.append((n, outcome))
            except Exception as exc:  # noqa: BLE001
                errors.append(str(exc))

        threads = [threading.Thread(target=loop, args=(i, s)) for i, s in enumerate(workers)]
        for t in threads:
            t.start()
        for t in threads:
            t.join(60)
        check("no worker error or deadlock", not errors, errors)
        check("work was shared by more than one session", len({n for n, _ in seen}) > 1)
        check("120 deliveries, none repeated", [o for _, o in seen] == ["delivered"] * 120, len(seen))
        check("every invitation has exactly one notification", all(self.inbox(i, "created") == 1 for i in invs))


SCENARIOS = [
    ("W1", "Two workers claim disjoint batches", "w1", ["CA09-T07"]),
    ("W2", "A lease expires and is reclaimed; the old token is rejected", "w2", ["CA09-T08", "CA09-T09", "OPS-001", "OPS-005"]),
    ("W3", "A stale delivery waits on an uncommitted reclaim", "w3", ["CA09-T09", "OPS-005"]),
    ("W4", "A lease expires while the delivery waits for a lock", "w4", ["CA09-T08", "CA09-T09"]),
    ("W5", "Cancellation commits before delivery", "w5", ["CA09-T11"]),
    ("W6", "Delivery commits before cancellation", "w6", ["CA09-T11"]),
    ("W7", "Overlapping expiry sweeps", "w7", ["CA09-T14"]),
    ("W8", "Expiry sweep against acceptance in both orders", "w8", ["CA09-T14"]),
    ("W9", "The same lease is delivered twice concurrently", "w9", ["CA09-T06", "OPS-002"]),
    ("W10", "Four workers drain one queue", "w10", ["CA09-T06", "CA09-T07", "OPS-002"]),
]


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--db-url", required=True)
    ap.add_argument("--out", required=True, type=Path)
    ap.add_argument("--log", required=True, type=Path)
    args = ap.parse_args()
    suite = Suite(args.db_url)

    def scenario(method):
        def run(check):
            getattr(suite, method)(check)
            pids = [s.pid for s in suite.sessions]
            check("independent backends", len(set(pids)) == len(pids) >= 2, len(pids))
        return run

    return run_scenarios(
        "CA09-CONCURRENCY", "independent-sessions", "scripts/rti-02/ca09-concurrency.py", suite.db,
        [(sid, title, scenario(method), ids) for sid, title, method, ids in SCENARIOS],
        suite.setup, suite.reset, args.out, args.log)


if __name__ == "__main__":
    sys.exit(main())
