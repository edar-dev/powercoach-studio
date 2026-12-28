#!/usr/bin/env python3
"""OUTBOX-01..08: acceptance event and outbox consumer on the disposable runtime.

The producer side is executed against the real RPCs. Consumer-dependent checks
are Blocked while the repository and the database contain no consumer: a test
adapter would not prove that the product delivers the event.
"""
from __future__ import annotations

import argparse
import json
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from final_verification_common import Blocked, Db, Evidence, cleanup_users, q, remember  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
PATTERN = "fv-outbox-%@example.test"
COACH = "00000000-0000-4000-81f0-0000000000c1"
ATHLETE = "00000000-0000-4000-81f0-0000000000a1"
TEMPLATE = "coach_athlete_invitation_accepted"


class Suite:
    def __init__(self, db: Db):
        self.db = db
        self.inv = None
        self.token = None
        self.rel = None
        self.first = None
        self.inventory = self.discover()

    def discover(self) -> dict:
        db_functions = self.db.rows(
            "SELECT n.nspname || '.' || p.proname AS name FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace "
            "WHERE n.nspname NOT IN ('pg_catalog','information_schema') "
            "AND (p.prosrc ILIKE '%notification_outbox%' OR p.prosrc ILIKE '%coach_athlete_invitation_accepted%') "
            "ORDER BY 1")
        consumers = self.db.rows(
            "SELECT n.nspname || '.' || p.proname AS name FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace "
            "WHERE n.nspname NOT IN ('pg_catalog','information_schema') AND p.prosrc ILIKE '%notification_outbox%' "
            "AND (p.prosrc ILIKE '%lease_token%' AND p.prosrc ILIKE '%claimed%' "
            "OR p.prosrc ILIKE '%status%sent%') ORDER BY 1")
        # The lifecycle RPCs only cancel delivery intents; they never claim or send.
        claimers = []
        for row in consumers:
            src = self.db.sql(
                "SELECT p.prosrc FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace "
                f"WHERE n.nspname || '.' || p.proname = {q(row['name'])} LIMIT 1;")
            lowered = src.lower()
            if "set status = 'claimed'" in lowered or "status = 'sent'" in lowered or "set status='claimed'" in lowered:
                claimers.append(row["name"])
        tracked = subprocess.run(["git", "-C", str(ROOT), "ls-files"], capture_output=True, text=True, check=True).stdout.splitlines()
        code_refs = []
        for rel in tracked:
            if rel.startswith(("docs/", "supabase/tests/", "supabase/harness/", "scripts/rti-02/", "supabase/migrations/")):
                continue
            path = ROOT / rel
            try:
                text = path.read_text(encoding="utf-8", errors="ignore")
            except OSError:
                continue
            if "notification_outbox" in text or TEMPLATE in text:
                code_refs.append(rel)
        tables = self.db.rows(
            "SELECT table_schema || '.' || table_name AS name FROM information_schema.tables "
            "WHERE table_schema='public' AND table_name IN ('user_notifications','notifications','notification_templates')")
        triggers = self.db.rows(
            "SELECT tgname FROM pg_trigger WHERE tgrelid='public.notification_outbox'::regclass AND NOT tgisinternal")
        return {
            "database_functions_referencing_outbox": [r["name"] for r in db_functions],
            "database_claim_or_send_functions": claimers,
            "application_code_references": code_refs,
            "in_app_notification_tables": [r["name"] for r in tables],
            "outbox_triggers": [r["name"] for r in triggers],
        }

    def rpc(self, actor: str, expr: str):
        out = self.db.sql(
            f"BEGIN; SET LOCAL ROLE authenticated; "
            f"SELECT set_config('request.jwt.claim.sub',{q(actor)},true) \\g /dev/null\n"
            f"SELECT {expr}; COMMIT;")
        return json.loads(out.splitlines()[-1])

    def setup(self):
        cleanup_users(self.db, PATTERN)
        self.db.sql(f"""
INSERT INTO auth.users (instance_id,id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at,
 raw_app_meta_data,raw_user_meta_data,is_super_admin) VALUES
 ('00000000-0000-0000-0000-000000000000','{COACH}','authenticated','authenticated','fv-outbox-coach@example.test',
  'local-only',now(),now(),now(),'{{}}','{{}}',false),
 ('00000000-0000-0000-0000-000000000000','{ATHLETE}','authenticated','authenticated','fv-outbox-athlete@example.test',
  'local-only',now(),now(),now(),'{{}}','{{}}',false);
INSERT INTO public.coach_entities (user_id,type,id,scope_id,payload,deleted)
VALUES ('{COACH}','customer','fv-outbox-customer','','{{"isArchived":false}}',false);
""")
        created = self.rpc(COACH, "public.create_coach_athlete_invitation('fv-outbox-customer',"
                           "'fv-outbox-athlete@example.test',NULL,'fv-outbox-create')")
        if created.get("code") != "created":
            raise RuntimeError(f"invitation setup failed: {created}")
        self.inv = created["invitation_id"]
        self.token = remember(self.db.sql(
            "SELECT extensions.pgp_sym_decrypt(secret_payload_ciphertext,"
            "(SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name='coach_athlete_outbox_v1')) "
            f"FROM public.notification_outbox WHERE resource_id={q(self.inv)} LIMIT 1;"))
        self.first = self.accept()
        if self.first.get("code") != "accepted":
            raise RuntimeError(f"acceptance setup failed: {self.first}")
        self.rel = self.first["relationship_id"]

    def accept(self):
        return self.rpc(ATHLETE, f"public.accept_coach_athlete_invitation({q(self.inv)},{q(self.token)},'fv-outbox-accept')")

    def events(self):
        return self.db.rows(
            "SELECT id,event_id,channel,resource_type,resource_id,template_key,payload,"
            "secret_payload_ciphertext IS NOT NULL AS has_secret,secret_key_version,status,attempt_count,"
            "next_attempt_at,claimed_by,sent_at,last_error_code "
            f"FROM public.notification_outbox WHERE resource_id IN ({q(self.rel)},{q(self.inv)}) "
            "ORDER BY created_at,id") if self.rel else []

    def state(self):
        return {"outbox": self.events(),
                "relationships": self.db.sql(
                    f"SELECT count(*) FROM public.coach_athlete_relationships WHERE coach_user_id='{COACH}';")}

    def acceptance_events(self):
        return [e for e in self.events() if e["resource_type"] == "relationship"]

    def blocked(self, rec, what):
        rec["observations"]["consumer_inventory"] = self.inventory
        raise Blocked(
            f"{what}: no outbox consumer, template registry or email dispatcher exists in the repository or database. "
            "D-06 stores the acceptance intent as channel 'in_app' for the Coach (R-71). "
            "In-app delivery, storage and routing are deferred to CA-09 and are not implemented.")

    def t01(self, check, rec):
        ev = self.acceptance_events()
        check("acceptance created exactly one relationship outbox intent", len(ev) == 1, ev)
        e = ev[0]
        check("intent is pending and never attempted", e["status"] == "pending" and e["attempt_count"] == 0, e)
        check("intent carries the acceptance template", e["template_key"] == TEMPLATE, e["template_key"])
        check("intent uses the approved in-app channel", e["channel"] == "in_app", e["channel"])
        delivery = [x for x in self.events() if x["resource_type"] == "invitation"]
        check("original invitation delivery secret was cleared",
              delivery and all(not x["has_secret"] and x["status"] == "cancelled" for x in delivery), delivery)

    def t02(self, check, rec):
        check("acceptance intent exists for a consumer to read", len(self.acceptance_events()) == 1)
        self.blocked(rec, "consumer recognition not demonstrated")

    def t03(self, check, rec):
        self.blocked(rec, "template resolution not demonstrated")

    def t04(self, check, rec):
        e = self.acceptance_events()[0]
        check("stored payload contains only the relationship identifier",
              e["payload"] == {"relationship_id": self.rel}, e["payload"])
        try:
            self.db.sql(
                "BEGIN; INSERT INTO public.notification_outbox(event_id,channel,resource_type,resource_id,template_key,payload) "
                f"VALUES (gen_random_uuid(),'email','relationship',{q(self.rel)},{q(TEMPLATE)},'[]'::jsonb); ROLLBACK;")
            rejected = False
        except RuntimeError as exc:
            rejected = "notification_outbox_payload_object_check" in str(exc)
        check("database rejects a non-object payload", rejected)
        self.blocked(rec, "consumer payload validation not demonstrated")

    def t05(self, check, rec):
        rel = self.db.obj(
            f"SELECT coach_user_id, athlete_profile_id, invitation_id FROM public.coach_athlete_relationships WHERE id={q(self.rel)}")
        check("relationship identifies the inviting Coach", rel and rel["coach_user_id"] == COACH, rel)
        e = self.acceptance_events()[0]
        rec["observations"]["stored_channel"] = e["channel"]
        rec["observations"]["product_routing_r71"] = "invitation accepted -> coach in-app"
        self.blocked(rec, "recipient resolution by a consumer not demonstrated")

    def t06(self, check, rec):
        e = self.acceptance_events()[0]
        text = json.dumps(e)
        check("stored intent contains no invitation token", self.token not in text)
        check("stored intent contains no email address", "@" not in json.dumps(e["payload"]))
        check("stored intent has no encrypted secret", not e["has_secret"] and e["secret_key_version"] is None)
        self.blocked(rec, "message construction not demonstrated")

    def t07(self, check, rec):
        e = self.acceptance_events()[0]
        try:
            self.db.sql(
                "BEGIN; INSERT INTO public.notification_outbox(event_id,channel,resource_type,resource_id,template_key,payload) "
                f"VALUES ({q(e['event_id'])},{q(e['channel'])},'relationship',{q(self.rel)},{q(TEMPLATE)},'{{}}'::jsonb); ROLLBACK;")
            rejected = False
        except RuntimeError as exc:
            rejected = "notification_outbox_event_channel_resource_key" in str(exc)
        check("database rejects a duplicate row for the same event, channel and resource", rejected)
        self.blocked(rec, "consumer retry and failure recovery not demonstrated")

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
    ap.add_argument("--evidence-dir", required=True, type=Path)
    args = ap.parse_args()
    db = Db(args.db_url)
    ev = Evidence(args.evidence_dir, "outbox-integration", "scripts/rti-02/outbox-integration.py", db)
    suite = None
    setup_error = None
    try:
        try:
            suite = Suite(db)
            suite.setup()
        except Exception as exc:  # noqa: BLE001
            setup_error = str(exc)
        for sid, title, method in TESTS:
            def run(check, rec, method=method):
                if setup_error:
                    raise RuntimeError("setup failed: " + setup_error)
                getattr(suite, method)(check, rec)
            ev.run(sid, title, run, "synthetic Coach and athlete; trusted database observer",
                   suite.state if suite else None)
    finally:
        cleanup_users(db, PATTERN)
    return ev.exit_code()


if __name__ == "__main__":
    sys.exit(main())
