#!/usr/bin/env python3
"""OUTBOX-01..08: invitation outbox producer and CA-09 consumer on the disposable runtime.

Producers are the real RPCs. The consumer is the real Edge Function, called through the
local gateway, so OUTBOX-02..07 pass only when the product path delivers the event.
Fault injection uses a temporary trigger that this script creates and removes on the
loopback database; no migration contains a fault hook.
"""
from __future__ import annotations

import argparse
import json
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ca09_common import invoke_worker  # noqa: E402
from final_verification_common import Db, Evidence, cleanup_users, local_status, q, remember  # noqa: E402

PATTERN = "fv-outbox-%@example.test"
COACH = "00000000-0000-4000-81f0-0000000000c1"
ATHLETE = "00000000-0000-4000-81f0-0000000000a1"
ATHLETE_EMAIL = "fv-outbox-athlete@example.test"
TEMPLATE = "coach_athlete_invitation_accepted"
CREATED = "coach_athlete_invitation_created"
DROP_FAULT = ("DROP TRIGGER IF EXISTS fv_outbox_fault ON public.in_app_notifications;"
              "DROP FUNCTION IF EXISTS public.fv_outbox_fault();")


class Suite:
    def __init__(self, db: Db, runtime_root: str, cli: str):
        self.db = db
        status = local_status(runtime_root, cli)
        self.api = status["API_URL"]
        self.service = status["SERVICE_ROLE_KEY"]
        self.inv = None
        self.token = None
        self.rel = None
        self.first = None
        self.seq = 0

    def rpc(self, actor: str, expr: str):
        out = self.db.sql(
            f"BEGIN; SET LOCAL ROLE authenticated; "
            f"SELECT set_config('request.jwt.claim.sub',{q(actor)},true) \\g /dev/null\n"
            f"SELECT {expr}; COMMIT;")
        return json.loads(out.splitlines()[-1])

    def cleanup(self):
        self.db.sql(DROP_FAULT)
        cleanup_users(self.db, PATTERN)

    def setup(self):
        self.cleanup()
        if self.db.sql("SELECT count(*) FROM public.notification_outbox WHERE channel <> 'email';") != "0":
            raise RuntimeError("in-app queue is not empty; claims are global")
        self.db.sql(f"""
INSERT INTO auth.users (instance_id,id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at,
 raw_app_meta_data,raw_user_meta_data,is_super_admin) VALUES
 ('00000000-0000-0000-0000-000000000000','{COACH}','authenticated','authenticated','fv-outbox-coach@example.test',
  'local-only',now(),now(),now(),'{{}}','{{}}',false),
 ('00000000-0000-0000-0000-000000000000','{ATHLETE}','authenticated','authenticated','{ATHLETE_EMAIL}',
  'local-only',now(),now(),now(),'{{}}','{{}}',false);
""")
        self.inv = self.invite()
        self.token = remember(self.db.sql(
            "SELECT extensions.pgp_sym_decrypt(secret_payload_ciphertext,"
            "(SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name='coach_athlete_outbox_v1')) "
            f"FROM public.notification_outbox WHERE resource_id={q(self.inv)} AND secret_payload_ciphertext IS NOT NULL;"))
        self.first = self.accept()
        if self.first.get("code") != "accepted":
            raise RuntimeError(f"acceptance setup failed: {self.first}")
        self.rel = self.first["relationship_id"]

    def invite(self) -> str:
        self.seq += 1
        cid = f"fv-outbox-customer-{self.seq}"
        self.db.sql("INSERT INTO public.coach_entities (user_id,type,id,scope_id,payload,deleted) VALUES "
                    f"('{COACH}','customer','{cid}','','{{\"isArchived\":false}}',false);")
        created = self.rpc(COACH, f"public.create_coach_athlete_invitation('{cid}','{ATHLETE_EMAIL}',NULL,'{cid}')")
        if created.get("code") != "created":
            raise RuntimeError(f"invitation setup failed: {created}")
        return created["invitation_id"]

    def accept(self):
        return self.rpc(ATHLETE, f"public.accept_coach_athlete_invitation({q(self.inv)},{q(self.token)},'fv-outbox-accept')")

    def worker(self, rec) -> dict:
        status, summary = invoke_worker(self.api, self.service)
        rec["observations"].setdefault("worker_runs", []).append({"http_status": status, "summary": summary})
        if not isinstance(summary, dict) or "claimed" not in summary:
            raise RuntimeError(f"worker invocation failed: HTTP {status}")
        return summary

    def events(self):
        return self.db.rows(
            "SELECT o.id,o.event_id,o.channel,o.resource_type,o.resource_id,o.template_key,o.payload,"
            "o.secret_payload_ciphertext IS NOT NULL AS has_secret,o.secret_key_version,o.status,o.attempt_count,"
            "o.next_attempt_at,o.claimed_by,o.sent_at,o.failed_at,o.last_error_code "
            f"FROM public.notification_outbox o WHERE o.resource_id IN ({q(self.rel)},{q(self.inv)}) "
            "ORDER BY o.created_at,o.id") if self.rel else []

    def inbox(self):
        return self.db.rows("SELECT n.* FROM public.in_app_notifications n "
                            f"WHERE n.recipient_user_id IN ('{COACH}','{ATHLETE}') ORDER BY n.created_at,n.id")

    def state(self):
        return {"outbox": self.events(), "inbox": self.inbox(),
                "relationships": self.db.sql(
                    f"SELECT count(*) FROM public.coach_athlete_relationships WHERE coach_user_id='{COACH}';")}

    def acceptance_events(self):
        return [e for e in self.events() if e["resource_type"] == "relationship"]

    def acceptance_inbox(self):
        event_id = self.acceptance_events()[0]["event_id"]
        return [n for n in self.inbox() if n["event_id"] == event_id]

    def raw_event(self, resource_id: str, payload: str, template: str = CREATED, resource_type: str = "invitation",
                  channel: str = "in_app") -> str:
        """An event no producer can create, for negative consumer tests."""
        return self.db.sql(
            "INSERT INTO public.notification_outbox(event_id,channel,resource_type,resource_id,template_key,payload,recipient_user_id) "
            f"VALUES (gen_random_uuid(),{q(channel)},{q(resource_type)},{q(resource_id)},{q(template)},{q(payload)}::jsonb,'{ATHLETE}') RETURNING id;")

    def row(self, outbox_id: str):
        return self.db.obj("SELECT status,attempt_count,last_error_code,"
                           "extract(epoch FROM next_attempt_at - clock_timestamp())::float8 AS due_in,"
                           "(SELECT count(*) FROM public.in_app_notifications n WHERE n.event_id=o.event_id) AS notifications "
                           f"FROM public.notification_outbox o WHERE id={q(outbox_id)}")

    def drop_raw(self, *ids: str):
        self.db.sql("DELETE FROM public.notification_outbox WHERE id IN (" + ",".join(q(i) for i in ids) + ");")

    def created_event(self) -> str:
        return self.db.sql(f"SELECT id FROM public.notification_outbox WHERE resource_id={q(self.invite())} AND channel='in_app';")

    def t01(self, check, rec):
        ev = self.acceptance_events()
        check("acceptance created exactly one relationship outbox intent", len(ev) == 1, ev)
        e = ev[0]
        check("intent is pending and never attempted", e["status"] == "pending" and e["attempt_count"] == 0, e)
        check("intent carries the acceptance template", e["template_key"] == TEMPLATE, e["template_key"])
        check("intent uses the approved in-app channel", e["channel"] == "in_app", e["channel"])
        delivery = [x for x in self.events() if x["resource_type"] == "invitation" and x["channel"] == "email"]
        check("original invitation delivery secret was cleared",
              delivery and all(not x["has_secret"] and x["status"] == "cancelled" for x in delivery), delivery)

    def t02(self, check, rec):
        check("the acceptance event is pending", [e["status"] for e in self.acceptance_events()] == ["pending"])
        summary = self.worker(rec)
        check("the consumer claims and delivers exactly this event",
              summary["ok"] and summary["claimed"] == 1 and summary["delivered"] == 1, summary)
        e = self.acceptance_events()[0]
        check("the event is acknowledged after one attempt",
              e["status"] == "sent" and e["sent_at"] is not None and e["attempt_count"] == 1 and e["claimed_by"] is None, e)
        check("one notification exists for the event", len(self.acceptance_inbox()) == 1)
        raw = self.raw_event(self.inv, json.dumps({"invitation_id": self.inv}), channel="push")
        self.worker(rec)
        state = self.row(raw)
        check("an unsupported channel is terminal without a notification",
              state["status"] == "failed" and state["last_error_code"] == "unsupported_channel" and state["notifications"] == 0, state)
        check("email-channel intents are not consumed",
              all(e["attempt_count"] == 0 for e in self.events() if e["channel"] == "email"))
        self.drop_raw(raw)

    def t03(self, check, rec):
        n = self.acceptance_inbox()[0]
        check("the versioned template is stored", (n["template_key"], n["template_version"]) == (TEMPLATE, 1), n)
        check("the presentation is the template constant",
              n["presentation"] == {"category": "coach_athlete_invitation", "action": "accepted"}, n["presentation"])
        check("the notification points to the relationship", (n["resource_type"], n["resource_id"]) == ("relationship", self.rel), n)
        ids = [self.raw_event(self.inv, json.dumps({"invitation_id": self.inv}), template="execution_completed"),
               self.raw_event(self.inv, json.dumps({"relationship_id": self.inv}), template=TEMPLATE)]
        self.worker(rec)
        states = [self.row(i) for i in ids]
        check("an unregistered template and a wrong resource type fail closed",
              [x["last_error_code"] for x in states] == ["unsupported_template", "unsupported_resource_type"]
              and all(x["status"] == "failed" and x["notifications"] == 0 for x in states), states)
        self.drop_raw(*ids)

    def t04(self, check, rec):
        e = self.acceptance_events()[0]
        check("the accepted payload contains only the relationship identifier", e["payload"] == {"relationship_id": self.rel}, e["payload"])
        try:
            self.raw_event(self.rel, "[]", TEMPLATE, "relationship")
            rejected = False
        except RuntimeError as exc:
            rejected = "notification_outbox_payload_object_check" in str(exc)
        check("database rejects a non-object payload", rejected)
        bad = [{}, {"invitation_id": None}, {"invitation_id": 1}, {"invitation_id": self.rel}, {"relationship_id": self.inv},
               {"invitation_id": self.inv, "recipient_user_id": COACH}, {"invitation_id": self.inv, "email": ATHLETE_EMAIL}]
        ids = [self.raw_event(self.inv, json.dumps(p)) for p in bad]
        summary = self.worker(rec)
        states = [self.row(i) for i in ids]
        check("each malformed payload is terminal after one attempt without a notification",
              summary["failed"] == len(bad) and all(
                  x["status"] == "failed" and x["last_error_code"] == "invalid_payload" and x["attempt_count"] == 1
                  and x["notifications"] == 0 for x in states), states)
        self.drop_raw(*ids)

    def t05(self, check, rec):
        rel = self.db.obj(
            f"SELECT coach_user_id FROM public.coach_athlete_relationships WHERE id={q(self.rel)}")
        n = self.acceptance_inbox()
        check("the recipient is the Coach of the authoritative relationship",
              [x["recipient_user_id"] for x in n] == [rel["coach_user_id"]] == [COACH], n)
        listing = "COALESCE((SELECT jsonb_agg(to_jsonb(t)) FROM public.list_my_in_app_notifications() t),'[]')"
        check("the Coach lists the notification", [x["resource_id"] for x in self.rpc(COACH, listing)] == [self.rel])
        check("the athlete does not see it", self.rel not in [x["resource_id"] for x in self.rpc(ATHLETE, listing)])
        stranger = self.db.sql("SELECT gen_random_uuid();")
        raw = self.created_event()
        self.db.sql(f"UPDATE public.notification_outbox SET recipient_user_id={q(stranger)} WHERE id={q(raw)};")
        self.worker(rec)
        state = self.row(raw)
        check("a recipient that differs from the verified Auth identity is refused",
              state["status"] == "failed" and state["last_error_code"] == "recipient_unresolved" and state["notifications"] == 0, state)

    def t06(self, check, rec):
        text = json.dumps(self.inbox())
        check("notifications were built", len(self.inbox()) >= 1)
        check("no notification contains the invitation token", self.token not in text)
        check("no notification contains an email address", "@" not in text)
        check("no notification contains Customer or ciphertext data", "fv-outbox-customer" not in text and "cipher" not in text)
        e = self.acceptance_events()[0]
        check("stored intent has no encrypted secret", not e["has_secret"] and e["secret_key_version"] is None)
        name = subprocess.run(["docker", "ps", "--filter", "name=supabase_edge_runtime_", "--format", "{{.Names}}"],
                              capture_output=True, text=True, timeout=30, check=True).stdout.split()
        check("one local Edge runtime is running", len(name) == 1, name)
        logs = subprocess.run(["docker", "logs", name[0]], capture_output=True, text=True, timeout=30, check=True)
        lines = [x for x in (logs.stdout + logs.stderr).splitlines() if '"event":"' in x]
        joined = "\n".join(lines)
        check("the worker logged its runs", '"event":"worker_run"' in joined, len(lines))
        check("worker logs contain no token, email, user id or credential",
              not any(v in joined for v in (self.token, "@", COACH, ATHLETE, self.service, "lease_token")))

    def t07(self, check, rec):
        event = self.acceptance_events()[0]
        try:
            self.db.sql(
                "BEGIN; INSERT INTO public.notification_outbox(event_id,channel,resource_type,resource_id,template_key,payload) "
                f"VALUES ({q(event['event_id'])},{q(event['channel'])},'relationship',{q(self.rel)},{q(TEMPLATE)},'{{}}'::jsonb); ROLLBACK;")
            rejected = False
        except RuntimeError as exc:
            rejected = "notification_outbox_event_channel_resource_key" in str(exc)
        check("database rejects a duplicate row for the same event, channel and resource", rejected)
        self.db.sql(f"UPDATE public.notification_outbox SET status='pending',sent_at=NULL WHERE id={q(event['id'])};")
        summary = self.worker(rec)
        check("a replayed event is recognized as a duplicate", summary["duplicate"] == 1 and summary["delivered"] == 0, summary)
        check("the Coach still has one notification", len(self.acceptance_inbox()) == 1)

        failing = self.created_event()
        self.db.sql("CREATE FUNCTION public.fv_outbox_fault() RETURNS trigger LANGUAGE plpgsql AS "
                    "$$BEGIN RAISE EXCEPTION 'fv_outbox_fault'; END$$;"
                    "CREATE TRIGGER fv_outbox_fault BEFORE INSERT ON public.in_app_notifications "
                    "FOR EACH ROW EXECUTE FUNCTION public.fv_outbox_fault();")
        summary = self.worker(rec)
        self.db.sql(DROP_FAULT)
        state = self.row(failing)
        check("a database fault schedules a retry inside the first backoff window",
              summary["retry_scheduled"] == 1 and state["status"] == "pending" and state["last_error_code"] == "delivery_error"
              and state["due_in"] is not None and state["due_in"] <= 30 and state["notifications"] == 0, state)
        # Full jitter can make the retry due at once, so the early check needs a fixed time.
        self.db.sql(f"UPDATE public.notification_outbox SET next_attempt_at=clock_timestamp()+interval '1 minute' WHERE id={q(failing)};")
        check("the retry is not due early", self.worker(rec)["claimed"] == 0)
        self.db.sql(f"UPDATE public.notification_outbox SET next_attempt_at=clock_timestamp() WHERE id={q(failing)};")
        summary = self.worker(rec)
        state = self.row(failing)
        check("the retry delivers one notification on attempt 2",
              summary["delivered"] == 1 and state["status"] == "sent" and state["attempt_count"] == 2 and state["notifications"] == 1, state)

        crashed = self.created_event()
        self.db.sql("SET ROLE service_role; SELECT public.claim_notification_outbox('fv-crashed');")
        check("a live lease of a crashed worker is not taken", self.worker(rec)["claimed"] == 0)
        self.db.sql(f"UPDATE public.notification_outbox SET lease_expires_at=clock_timestamp() WHERE id={q(crashed)};")
        summary = self.worker(rec)
        state = self.row(crashed)
        check("after lease expiry the consumer recovers with one notification",
              summary["delivered"] == 1 and state["status"] == "sent" and state["attempt_count"] == 2 and state["notifications"] == 1, state)

    def t08(self, check, rec):
        before = self.events()
        replay = self.accept()
        check("acceptance replay returns the same relationship",
              replay.get("code") == "accepted" and replay.get("replayed") is True
              and replay.get("relationship_id") == self.rel, replay)
        check("replay created no additional outbox event", self.events() == before)
        check("exactly one acceptance intent remains", len(self.acceptance_events()) == 1)
        check("the remaining intent stays on the in-app channel",
              self.acceptance_events()[0]["channel"] == "in_app", self.acceptance_events()[0]["channel"])


TESTS = [
    ("OUTBOX-01", "Acceptance creates exactly one outbox intent", "t01"),
    ("OUTBOX-02", "Consumer recognizes the acceptance event", "t02"),
    ("OUTBOX-03", "Acceptance template is resolved", "t03"),
    ("OUTBOX-04", "Acceptance payload is validated", "t04"),
    ("OUTBOX-05", "Recipient is resolved under the existing security model", "t05"),
    ("OUTBOX-06", "Message is built without tokens or secrets", "t06"),
    ("OUTBOX-07", "Retry does not duplicate and consumer failure is recoverable", "t07"),
    ("OUTBOX-08", "Acceptance replay does not create a second event", "t08"),
]


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--db-url", required=True)
    ap.add_argument("--runtime-root", required=True)
    ap.add_argument("--cli", required=True)
    ap.add_argument("--evidence-dir", required=True, type=Path)
    args = ap.parse_args()
    db = Db(args.db_url)
    ev = Evidence(args.evidence_dir, "outbox-integration", "scripts/rti-02/outbox-integration.py", db)
    suite = None
    setup_error = None
    try:
        try:
            suite = Suite(db, args.runtime_root, args.cli)
            suite.setup()
        except Exception as exc:  # noqa: BLE001
            setup_error = str(exc)
        for sid, title, method in TESTS:
            def run(check, rec, method=method):
                if setup_error:
                    raise RuntimeError("setup failed: " + setup_error)
                getattr(suite, method)(check, rec)
            ev.run(sid, title, run, "synthetic Coach and athlete; Edge Function with the local server credential",
                   suite.state if suite else None)
    finally:
        if suite is not None:
            suite.cleanup()
    return ev.exit_code()


if __name__ == "__main__":
    sys.exit(main())
