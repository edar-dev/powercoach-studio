#!/usr/bin/env python3
"""GOTRUE-01..10: real Supabase Auth and PostgREST on the disposable local stack.

The default local Auth service auto-confirms email addresses. Email verification
is therefore exercised against a second instance of the SAME GoTrue image, on the
same disposable database, with auto-confirmation disabled and a local Mailpit
sink. The default service and tracked configuration are not changed.
"""
from __future__ import annotations

import argparse
import base64
import hashlib
import hmac
import html
import json
import os
import re
import secrets
import subprocess
import sys
import tempfile
import time
import urllib.parse
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from final_verification_common import (  # noqa: E402
    Blocked, Db, Evidence, cleanup_users, http, local_status, q, remember, require_loopback, wait_for,
)

IDS = [f"GOTRUE-{i:02d}" for i in range(1, 11)]
PATTERN = "fv-gotrue-%@example.test"
MAIL_IMAGE = "public.ecr.aws/supabase/mailpit:v1.31.3"


def b64(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def decode(token: str) -> dict:
    part = token.split(".")[1]
    return json.loads(base64.urlsafe_b64decode(part + "=" * (-len(part) % 4)))


def sign(claims: dict, secret: str) -> str:
    head = b64(json.dumps({"alg": "HS256", "typ": "JWT"}, separators=(",", ":")).encode())
    body = b64(json.dumps(claims, separators=(",", ":")).encode())
    sig = b64(hmac.new(secret.encode(), f"{head}.{body}".encode(), hashlib.sha256).digest())
    return remember(f"{head}.{body}.{sig}")


def docker(*args, check=True) -> str:
    p = subprocess.run(["docker", *args], capture_output=True, text=True, timeout=120)
    if check and p.returncode != 0:
        raise RuntimeError(f"docker {args[0]} failed: {p.stderr.strip()[:500]}")
    return p.stdout.strip()


class StrictAuth:
    """Second GoTrue instance of the identical image with email confirmation required."""

    def __init__(self, db_url: str):
        self.db_port = str(urllib.parse.urlparse(db_url).port)
        suffix = secrets.token_hex(3)
        self.auth = f"rti02-gotrue-strict-{suffix}"
        self.mail = f"rti02-gotrue-mail-{suffix}"
        self.url = ""
        self.mail_url = ""
        self.info: dict = {}

    def start(self):
        db_name = None
        for line in docker("ps", "--format", "{{.Names}}\t{{.Ports}}").splitlines():
            name, _, ports = line.partition("\t")
            if name.startswith("supabase_db_") and f":{self.db_port}->" in ports:
                db_name = name
        if not db_name:
            raise RuntimeError("disposable database container not found")
        auth_name = "supabase_auth_" + db_name[len("supabase_db_"):]
        inspect = json.loads(docker("inspect", auth_name))[0]
        env = dict(e.split("=", 1) for e in inspect["Config"]["Env"] if "=" in e)
        self.info = {
            "gotrue_image": inspect["Config"]["Image"],
            "default_mailer_autoconfirm": env.get("GOTRUE_MAILER_AUTOCONFIRM"),
            "default_jwt_expiry_seconds": env.get("GOTRUE_JWT_EXP"),
            "strict_mailer_autoconfirm": "false",
            "mail_image": MAIL_IMAGE,
        }
        network = next(iter(inspect["NetworkSettings"]["Networks"]))
        docker("run", "-d", "--rm", "--name", self.mail, "--network", network,
               "-p", "127.0.0.1::8025", MAIL_IMAGE)
        env.update({
            "GOTRUE_MAILER_AUTOCONFIRM": "false",
            "GOTRUE_SMTP_HOST": self.mail,
            "GOTRUE_SMTP_PORT": "1025",
        })
        fd, path = tempfile.mkstemp(prefix="rti02-gotrue-")
        try:
            with os.fdopen(fd, "w") as f:
                for k, v in env.items():
                    if "\n" in v:
                        raise RuntimeError(f"unsupported multiline Auth setting: {k}")
                    f.write(f"{k}={v}\n")
            docker("run", "-d", "--rm", "--name", self.auth, "--network", network,
                   "-p", "127.0.0.1::9999", "--env-file", path, inspect["Config"]["Image"], "auth")
        finally:
            os.unlink(path)

        def port(name, inner):
            value = docker("port", name, f"{inner}/tcp").splitlines()[0]
            return value.rsplit(":", 1)[1]

        self.url = f"http://127.0.0.1:{port(self.auth, 9999)}"
        self.mail_url = f"http://127.0.0.1:{port(self.mail, 8025)}"

        def healthy():
            try:
                return http(self.url, "GET", "/health")[0] == 200
            except OSError:
                return False
        if not wait_for(healthy, 30):
            raise RuntimeError("strict GoTrue instance did not become healthy")

    def token_for(self, email: str) -> str:
        def find():
            status, data = http(self.mail_url, "GET", "/api/v1/messages")
            if status != 200:
                return None
            for m in data.get("messages", []):
                if any(t.get("Address", "").lower() == email.lower() for t in m.get("To", [])):
                    _, full = http(self.mail_url, "GET", "/api/v1/message/" + m["ID"])
                    match = re.search(r'href="([^"]+)"', full.get("HTML", ""))
                    if match:
                        link = html.unescape(match.group(1))
                        token = urllib.parse.parse_qs(urllib.parse.urlparse(link).query).get("token", [None])[0]
                        if token:
                            return remember(token)
            return None
        token = wait_for(find, 15)
        if not token:
            raise AssertionError("verification email not captured by the local mail sink")
        return token

    def stop(self):
        for name in (self.auth, self.mail):
            subprocess.run(["docker", "rm", "-f", name], capture_output=True, text=True, timeout=60)


class Suite:
    def __init__(self, args):
        self.db = Db(args.db_url)
        self.status = local_status(args.runtime_root, args.cli)
        self.api = require_loopback(self.status["API_URL"])
        self.anon = self.status.get("ANON_KEY") or self.status["PUBLISHABLE_KEY"]
        self.service = self.status.get("SERVICE_ROLE_KEY")
        self.strict = StrictAuth(args.db_url)
        self.password = remember("Fv-" + secrets.token_urlsafe(18))
        self.users: dict[str, dict] = {}
        self.seq = 0

    # --- helpers -----------------------------------------------------------
    def email(self, label: str) -> str:
        self.seq += 1
        return f"fv-gotrue-{label}-{self.seq}@example.test"

    def auth(self, method, path, body=None, token=None, strict=False):
        if strict:
            if not self.strict.url:
                raise Blocked("strict GoTrue instance unavailable")
            return http(self.strict.url, method, path, body, token=token)
        return http(self.api, method, "/auth/v1" + path, body, token=token, key=self.anon)

    def rpc(self, name, body, token=None):
        return http(self.api, "POST", "/rest/v1/rpc/" + name, body,
                    token=token or self.anon, key=self.anon)

    def code(self, rec, response):
        status, value = response
        code = None
        if isinstance(value, dict):
            code = value.get("error_code") or value.get("code") or value.get("error")
        if status >= 400 and code is None:
            code = f"http_{status}"
        rec["observations"].setdefault("responses", []).append({"http_status": status, "code": code})
        return status, code, value

    def signup(self, label, email=None, data=None, strict=False):
        email = email or self.email(label)
        body = {"email": email, "password": self.password}
        if data is not None:
            body["data"] = data
        status, value = self.auth("POST", "/signup", body, strict=strict)
        if status != 200 or not isinstance(value, dict):
            raise AssertionError(f"signup {label}: HTTP {status} {value if not isinstance(value, dict) else value.get('error_code')}")
        user = value.get("user") or value
        entry = {"id": user["id"], "email": user["email"], "label": label}
        if value.get("access_token"):
            entry.update(token=value["access_token"], refresh=value.get("refresh_token"))
        self.users[label] = entry
        return entry, value

    def login(self, user, email=None, password=None, strict=False):
        status, value = self.auth("POST", "/token?grant_type=password",
                                  {"email": email or user["email"], "password": password or self.password},
                                  strict=strict)
        if status == 200 and isinstance(value, dict):
            user.update(token=value["access_token"], refresh=value.get("refresh_token"))
        return status, value

    def verify(self, user):
        token = self.strict.token_for(user["email"])
        return self.auth("POST", "/verify", {"type": "signup", "token_hash": token}, strict=True)

    def coach(self):
        if "coach" not in self.users:
            self.signup("coach")
        c = self.users["coach"]
        return c

    def customer(self, label):
        c = self.coach()
        self.seq += 1
        cid = f"fv-gotrue-{label}-{self.seq}"
        self.db.sql(
            "INSERT INTO public.coach_entities (user_id,type,id,scope_id,payload,deleted) VALUES "
            f"({q(c['id'])},'customer',{q(cid)},'',{q(json.dumps({'id': cid, 'isArchived': False}))}::jsonb,false);")
        return cid

    def invite(self, email, label="inv"):
        c = self.coach()
        cid = self.customer(label)
        status, value = self.rpc("create_coach_athlete_invitation", {
            "p_customer_id": cid, "p_recipient_email": email, "p_message": None,
            "p_idempotency_key": "create-" + cid}, c["token"])
        if status != 200 or not isinstance(value, dict) or value.get("code") != "created":
            raise AssertionError(f"create invitation failed: HTTP {status} {value}")
        inv = value["invitation_id"]
        token = self.db.sql(
            "SELECT extensions.pgp_sym_decrypt(o.secret_payload_ciphertext,"
            "(SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name='coach_athlete_outbox_v1')) "
            f"FROM public.notification_outbox o WHERE o.resource_id={q(inv)} AND o.secret_payload_ciphertext IS NOT NULL LIMIT 1;")
        remember(token)
        return {"id": inv, "token": token, "customer": cid}

    def accept(self, user_token, inv, key=None, extra=None):
        self.seq += 1
        body = {"p_invitation_id": inv["id"], "p_raw_token": inv["token"],
                "p_idempotency_key": key or f"accept-{inv['id']}-{self.seq}"}
        body.update(extra or {})
        return self.rpc("accept_coach_athlete_invitation", body, user_token)

    def inv_status(self, inv):
        return self.db.sql(f"SELECT status FROM public.coach_athlete_invitations WHERE id={q(inv['id'])};")

    def user_state(self, uid):
        return self.db.obj(
            "SELECT u.id, u.email, u.email_confirmed_at IS NOT NULL AS email_confirmed, "
            "(SELECT count(*) FROM auth.sessions s WHERE s.user_id=u.id) AS sessions, "
            "(SELECT count(*) FROM public.athlete_profiles p WHERE p.user_id=u.id) AS athlete_profiles "
            f"FROM auth.users u WHERE u.id={q(uid)}")

    def state(self):
        return {
            "users": {label: self.user_state(u["id"]) for label, u in self.users.items()},
            "domain_counts": self.db.obj(
                "SELECT (SELECT count(*) FROM public.coach_athlete_invitations i JOIN auth.users u ON u.id=i.coach_user_id "
                f"WHERE u.email LIKE {q(PATTERN)}) AS invitations, "
                "(SELECT count(*) FROM public.coach_athlete_relationships r JOIN auth.users u ON u.id=r.coach_user_id "
                f"WHERE u.email LIKE {q(PATTERN)}) AS relationships, "
                "(SELECT count(*) FROM public.coach_customer_athlete_mappings m JOIN auth.users u ON u.id=m.coach_user_id "
                f"WHERE u.email LIKE {q(PATTERN)}) AS mappings"),
        }

    # --- tests -------------------------------------------------------------
    def t01(self, check, rec):
        u, value = self.signup("signup")
        st = self.user_state(u["id"])
        check("default GoTrue signup created the Auth user", st and st["email"] == u["email"])
        check("default signup returned a session", bool(value.get("access_token")))
        check("signup alone creates no AthleteProfile", st["athlete_profiles"] == 0, st)
        s, dup = self.auth("POST", "/signup", {"email": u["email"], "password": self.password})
        count = self.db.sql(f"SELECT count(*) FROM auth.users WHERE email={q(u['email'])};")
        check("duplicate signup does not create a second Auth user", count == "1", {"http_status": s, "count": count})
        s2, bad = self.auth("POST", "/signup", {"email": "not-an-email", "password": self.password})
        self.code(rec, (s2, bad))
        check("malformed email signup is rejected", s2 == 400, s2)
        rec["observations"]["default_mailer_autoconfirm"] = self.strict.info.get("default_mailer_autoconfirm")
        rec["observations"]["default_signup_email_confirmed"] = st["email_confirmed"]

    def t02(self, check, rec):
        u, value = self.signup("verify", strict=True)
        check("strict signup returns no session before verification", not value.get("access_token"))
        check("Auth user is initially unverified", self.user_state(u["id"])["email_confirmed"] is False)
        s, v = self.login(u, strict=True)
        self.code(rec, (s, v))
        check("login before verification is rejected", s == 400 and v.get("error_code") == "email_not_confirmed", s)
        s, v = self.auth("POST", "/verify", {"type": "signup", "token_hash": "0" * 56}, strict=True)
        self.code(rec, (s, v))
        check("invalid verification token is rejected", s >= 400, s)
        check("invalid token leaves user unverified", self.user_state(u["id"])["email_confirmed"] is False)
        token = self.strict.token_for(u["email"])
        s, v = self.auth("POST", "/verify", {"type": "signup", "token_hash": token}, strict=True)
        self.code(rec, (s, v))
        check("token from the local verification email is accepted", s == 200 and bool(v.get("access_token")), s)
        check("Auth user is now verified", self.user_state(u["id"])["email_confirmed"] is True)
        s, v = self.auth("POST", "/verify", {"type": "signup", "token_hash": token}, strict=True)
        self.code(rec, (s, v))
        check("verification token cannot be reused", s >= 400, s)
        rec["error_code"] = None

    def t03(self, check, rec):
        u, _ = self.signup("login")
        s, v = self.login(u, password="wrong-" + self.password)
        self.code(rec, (s, v))
        check("wrong password is rejected", s == 400, s)
        s, v = self.login(u)
        self.code(rec, (s, v))
        check("correct password returns access and refresh tokens",
              s == 200 and bool(v.get("access_token")) and bool(v.get("refresh_token")), s)
        s, me = self.auth("GET", "/user", token=u["token"])
        check("GoTrue resolves the session to the same user", s == 200 and me.get("id") == u["id"], s)
        sid = decode(u["token"]).get("session_id")
        check("session row exists in auth.sessions",
              self.db.sql(f"SELECT count(*) FROM auth.sessions WHERE id={q(sid)} AND user_id={q(u['id'])};") == "1")

    def t04(self, check, rec):
        c = self.coach()
        claims = decode(c["token"])
        check("JWT subject is the Auth user", claims.get("sub") == c["id"])
        check("JWT role and audience are authenticated",
              claims.get("role") == "authenticated" and claims.get("aud") == "authenticated")
        check("JWT email matches the Auth user", claims.get("email") == c["email"])
        check("JWT has an expiry", isinstance(claims.get("exp"), int) and claims["exp"] > claims.get("iat", 0))
        # auth.uid() evaluated with the exact claims issued by GoTrue.
        uid = self.db.sql(
            f"BEGIN; SELECT set_config('request.jwt.claims', {q(json.dumps(claims))}, true); "
            "SELECT set_config('request.jwt.claim.sub','',true); "
            "SELECT 'uid=' || auth.uid()::text; "
            "SELECT 'ctx=' || user_id::text FROM public.coach_athlete_auth_context(); ROLLBACK;")
        check("auth.uid() derives the JWT subject", f"uid={c['id']}" in uid.splitlines())
        check("coach_athlete_auth_context() derives the same identity", f"ctx={c['id']}" in uid.splitlines())
        inv = self.invite(self.email("claims-recipient"), "claims")
        owner = self.db.sql(f"SELECT coach_user_id FROM public.coach_athlete_invitations WHERE id={q(inv['id'])};")
        check("PostgREST RPC stored the JWT subject as Coach", owner == c["id"])
        rec["observations"]["jwt_claim_names"] = sorted(claims.keys())

    def t05(self, check, rec):
        u, _ = self.signup("unverified", data={"email_verified": True, "email_confirmed_at": "2026-01-01T00:00:00Z",
                                               "confirmed": True}, strict=True)
        st = self.user_state(u["id"])
        check("signup metadata cannot confirm the email", st["email_confirmed"] is False, st)
        inv = self.invite(u["email"], "unverified")
        # A session-bearing token for an unverified user cannot be obtained by password login.
        s, v = self.login(u, strict=True)
        self.code(rec, (s, v))
        check("unverified user receives no password session", s == 400 and not (isinstance(v, dict) and v.get("access_token")))
        # Exercise the RPC itself with a gateway-valid JWT for the unverified subject.
        claims = dict(decode(self.coach()["token"]))
        claims.update(sub=u["id"], email=u["email"], session_id=None)
        claims.pop("session_id", None)
        unverified_jwt = sign(claims, self.status["JWT_SECRET"])
        s, v = self.accept(unverified_jwt, inv)
        self.code(rec, (s, v))
        check("RPC rejects the unverified identity", s == 200 and v.get("code") == "invitation_unavailable", v)
        check("invitation remains Pending and no profile exists",
              self.inv_status(inv) == "pending" and self.user_state(u["id"])["athlete_profiles"] == 0)
        s, inbox = self.rpc("list_my_invitation_inbox", {}, unverified_jwt)
        check("unverified identity sees an empty inbox", s == 200 and inbox == [], inbox)
        s, v = self.verify(u)
        check("verification through GoTrue succeeds", s == 200, s)
        u["token"] = v["access_token"]
        s, v = self.accept(u["token"], inv)
        self.code(rec, (s, v))
        check("verified user accepts the invitation", s == 200 and v.get("code") == "accepted", v)
        check("invitation is Accepted", self.inv_status(inv) == "accepted")
        rec["observations"]["unverified_rpc_probe"] = (
            "GoTrue issues no password session to an unverified user; the unverified RPC probe used a locally signed "
            "JWT for that subject, sent through PostgREST.")

    def t06(self, check, rec):
        raw = f"FV-GoTrue-Norm.{secrets.token_hex(3)}+Tag@Example.TEST"
        u, _ = self.signup("normalized", email=raw)
        stored = self.user_state(u["id"])["email"]
        check("GoTrue stores the address lower-cased", stored == raw.lower(), stored)
        inv = self.invite("  " + raw.upper() + " ", "normalized")
        other, _ = self.signup("mismatch")
        s, v = self.accept(other["token"], inv)
        self.code(rec, (s, v))
        check("different verified email cannot accept", s == 200 and v.get("code") == "invitation_unavailable", v)
        alias_email = stored.replace("+tag", "")
        alias, _ = self.signup("alias", email=alias_email)
        s, v = self.accept(alias["token"], inv)
        self.code(rec, (s, v))
        check("plus-tag alias is not treated as the same recipient",
              s == 200 and v.get("code") == "invitation_unavailable", v)
        check("mismatched attempts leave invitation Pending", self.inv_status(inv) == "pending")
        s, v = self.login(u, email=raw.upper())
        check("login is case-insensitive for the same address", s == 200, s)
        s, v = self.accept(u["token"], inv)
        self.code(rec, (s, v))
        check("case and surrounding whitespace differences are accepted", s == 200 and v.get("code") == "accepted", v)

        # Email change through GoTrue: old JWT must not authorize the old address.
        changer, _ = self.signup("changer")
        old_inv = self.invite(changer["email"], "change-old")
        old_token = changer["token"]
        new_email = self.email("changed")
        s, v = http(self.api, "PUT", "/auth/v1/admin/users/" + changer["id"],
                    {"email": new_email, "email_confirm": True}, token=self.service, key=self.service)
        check("local Auth admin API changes the current email", s == 200, s)
        changer["email"] = new_email
        s, v = self.accept(old_token, old_inv)
        self.code(rec, (s, v))
        check("stale JWT email does not authorize the old invitation",
              s == 200 and v.get("code") == "invitation_unavailable", v)
        check("old invitation remains Pending", self.inv_status(old_inv) == "pending")

    def t07(self, check, rec):
        c = self.coach()
        before = self.state()["domain_counts"]
        claims = decode(c["token"])
        expired = dict(claims, iat=int(time.time()) - 7200, exp=int(time.time()) - 3600)
        tampered_claims = dict(claims, sub=self.users.get("signup", c)["id"] if self.users.get("signup") else c["id"])
        head, _, sig = c["token"].split(".")
        tampered = remember(f"{head}.{b64(json.dumps(tampered_claims).encode())}.{sig}")
        none_token = remember(b64(b'{"alg":"none","typ":"JWT"}') + "." + b64(json.dumps(claims).encode()) + ".")
        probes = {
            "expired": sign(expired, self.status["JWT_SECRET"]),
            "wrong_signature": sign(claims, "incorrect-local-signing-secret-0123456789"),
            "tampered": tampered,
            "alg_none": none_token,
            "malformed": "not-a-jwt",
        }
        cid = self.customer("invalid-token")
        for name, token in probes.items():
            s, v = self.rpc("create_coach_athlete_invitation", {
                "p_customer_id": cid, "p_recipient_email": self.email("invalid"), "p_message": None,
                "p_idempotency_key": "invalid-" + name}, token)
            self.code(rec, (s, v))
            check(f"PostgREST rejects {name} token", s == 401, {"http_status": s, "body": v})
            s2, v2 = self.auth("GET", "/user", token=token)
            self.code(rec, (s2, v2))
            check(f"GoTrue rejects {name} token", s2 in (401, 403), s2)
        s, v = self.auth("POST", "/token?grant_type=refresh_token", {"refresh_token": "invalid-refresh-token"})
        self.code(rec, (s, v))
        check("invalid refresh token is rejected", s >= 400, s)
        after = self.state()["domain_counts"]
        check("rejected tokens created no invitation or relationship", before == after, {"before": before, "after": after})
        rec["error_code"] = None

    def t08(self, check, rec):
        u, _ = self.signup("logout")
        token, refresh = u["token"], u["refresh"]
        sid = decode(token)["session_id"]
        s, v = self.auth("POST", "/logout?scope=local", token=token)
        self.code(rec, (s, v))
        check("logout succeeds", s in (200, 204), s)
        check("logout removes the Auth session",
              self.db.sql(f"SELECT count(*) FROM auth.sessions WHERE id={q(sid)};") == "0")
        s, v = self.auth("POST", "/token?grant_type=refresh_token", {"refresh_token": refresh})
        self.code(rec, (s, v))
        check("refresh token is invalid after logout", s >= 400, s)
        s, v = self.auth("GET", "/user", token=token)
        self.code(rec, (s, v))
        check("GoTrue rejects the logged-out access token", s in (401, 403), s)
        s, v = self.rpc("list_my_coach_invitations", {}, token)
        rec["observations"]["postgrest_after_logout"] = {
            "http_status": s,
            "access_token_still_accepted_until_expiry": s == 200,
            "note": "PostgREST validates stateless JWT signature and expiry; this records observed behavior.",
        }
        s, v = self.login(u)
        check("user can obtain a new session after logout", s == 200 and bool(v.get("access_token")), s)

    def t09(self, check, rec):
        c = self.coach()
        a, _ = self.signup("athlete-a")
        b, _ = self.signup("athlete-b")
        inv_a = self.invite(a["email"], "rpc-a")
        inv_b = self.invite(b["email"], "rpc-b")
        s, inbox_a = self.rpc("list_my_invitation_inbox", {}, a["token"])
        s2, inbox_b = self.rpc("list_my_invitation_inbox", {}, b["token"])
        check("each athlete inbox contains only its own invitation",
              s == 200 and s2 == 200
              and [x["invitation_id"] for x in inbox_a] == [inv_a["id"]]
              and [x["invitation_id"] for x in inbox_b] == [inv_b["id"]], {"a": inbox_a, "b": inbox_b})
        s, v = self.rpc("resend_coach_athlete_invitation", {"p_invitation_id": inv_a["id"], "p_idempotency_key": "gt-resend"}, c["token"])
        self.code(rec, (s, v))
        check("Coach resends with a real JWT", s == 200 and v.get("code") == "delivery_queued", v)
        s, v = self.accept(a["token"], inv_a, key="gt-accept-a")
        self.code(rec, (s, v))
        check("athlete A accepts with a real JWT", s == 200 and v.get("code") == "accepted", v)
        rel = v["relationship_id"]
        s, v = self.accept(a["token"], inv_a, key="gt-accept-a")
        check("replay returns the same relationship", s == 200 and v.get("relationship_id") == rel and v.get("replayed") is True, v)
        s, v = self.rpc("reject_coach_athlete_invitation", {"p_invitation_id": inv_b["id"], "p_idempotency_key": "gt-reject-b"}, b["token"])
        self.code(rec, (s, v))
        check("athlete B rejects with a real JWT", s == 200 and v.get("code") == "rejected", v)
        s, listing = self.rpc("list_my_coach_invitations", {}, b["token"])
        check("athlete B Coach-list is empty", s == 200 and listing == [], listing)
        mapping = self.db.sql(f"SELECT mapping_id FROM public.coach_athlete_relationships WHERE id={q(rel)};")
        s, v = self.rpc("archive_coach_customer_athlete_mapping", {"p_mapping_id": mapping, "p_idempotency_key": "gt-archive"}, c["token"])
        self.code(rec, (s, v))
        check("archive is refused while the relationship is Active",
              s == 200 and v.get("code") == "relationship_must_be_revoked_first", v)
        inv_c = self.invite(self.email("revoke"), "rpc-revoke")
        s, v = self.rpc("revoke_coach_athlete_invitation", {"p_invitation_id": inv_c["id"], "p_idempotency_key": "gt-revoke"}, c["token"])
        self.code(rec, (s, v))
        check("Coach revokes with a real JWT", s == 200 and v.get("code") == "revoked", v)
        other, _ = self.signup("coach-other")
        cid = "fv-gotrue-other-" + secrets.token_hex(3)
        self.db.sql("INSERT INTO public.coach_entities (user_id,type,id,scope_id,payload,deleted) VALUES "
                    f"({q(other['id'])},'customer',{q(cid)},'','{{\"isArchived\":false}}',false);")
        s, v = self.rpc("create_coach_athlete_invitation", {"p_customer_id": cid, "p_recipient_email": a["email"],
                        "p_message": None, "p_idempotency_key": "gt-other"}, other["token"])
        check("second Coach creates an invitation", s == 200 and v.get("code") == "created", v)
        s, v = self.rpc("block_coach", {"p_invitation_id": v["invitation_id"], "p_idempotency_key": "gt-block"}, a["token"])
        self.code(rec, (s, v))
        check("athlete A blocks the second Coach with a real JWT", s == 200 and v.get("code") == "blocked", v)
        check("only athlete A has a profile",
              self.user_state(a["id"])["athlete_profiles"] == 1 and self.user_state(b["id"])["athlete_profiles"] == 0)

        # Anonymous and direct helper access.
        protected = {
            "create_coach_athlete_invitation": {"p_customer_id": "x", "p_recipient_email": "x@example.test", "p_message": None, "p_idempotency_key": "anon"},
            "list_my_coach_invitations": {},
            "list_my_invitation_inbox": {},
            "resend_coach_athlete_invitation": {"p_invitation_id": inv_a["id"], "p_idempotency_key": "anon"},
            "revoke_coach_athlete_invitation": {"p_invitation_id": inv_a["id"], "p_idempotency_key": "anon"},
            "reject_coach_athlete_invitation": {"p_invitation_id": inv_a["id"], "p_idempotency_key": "anon"},
            "block_coach": {"p_invitation_id": inv_a["id"], "p_idempotency_key": "anon"},
            "accept_coach_athlete_invitation": {"p_invitation_id": inv_a["id"], "p_raw_token": "x", "p_idempotency_key": "anon"},
            "archive_coach_customer_athlete_mapping": {"p_mapping_id": mapping, "p_idempotency_key": "anon"},
            "reactivate_coach_customer_athlete_mapping": {"p_mapping_id": mapping, "p_idempotency_key": "anon"},
        }
        before = self.state()["domain_counts"]
        denied = {}
        for name, body in protected.items():
            s, v = self.rpc(name, body)
            denied[name] = {"http_status": s, "code": v.get("code") if isinstance(v, dict) else None}
        rec["observations"]["anonymous"] = denied
        check("anonymous caller is denied on all ten RPCs",
              all(d["http_status"] in (401, 403) and d["code"] == "42501" for d in denied.values()), denied)
        for helper, body in {
            "coach_athlete_auth_context": {},
            "coach_athlete_generate_delivery_token": {},
            "coach_athlete_encrypt_delivery_secret": {"p_plaintext": "x"},
            "coach_athlete_lock_customer": {"p_coach_user_id": c["id"], "p_customer_id": "x"},
        }.items():
            s, v = self.rpc(helper, body, a["token"])
            check(f"authenticated caller cannot execute {helper}",
                  s in (401, 403, 404) and isinstance(v, dict) and v.get("code") in ("42501", "PGRST202"), 
                  {"http_status": s, "body": v})
        check("anonymous and helper probes changed no domain data", before == self.state()["domain_counts"])

    def t10(self, check, rec):
        c = self.coach()
        victim, _ = self.signup("victim")
        attacker, _ = self.signup("attacker", data={"sub": victim["id"], "user_id": victim["id"],
                                                     "role": "service_role", "email_verified": True})
        claims = decode(attacker["token"])
        check("metadata cannot change JWT subject or role",
              claims.get("sub") == attacker["id"] and claims.get("role") == "authenticated")
        s, v = self.auth("PUT", "/user", {"data": {"sub": victim["id"], "user_id": victim["id"]}}, token=attacker["token"])
        check("user metadata update does not change identity", s == 200 and v.get("id") == attacker["id"], s)
        inv = self.invite(victim["email"], "forge")
        before = self.state()["domain_counts"]
        for extra in ({"p_actor_user_id": victim["id"]}, {"p_user_id": victim["id"]}, {"auth_uid": victim["id"]}):
            s, v = self.accept(attacker["token"], inv, extra=extra)
            self.code(rec, (s, v))
            check(f"RPC rejects unexpected identity field {next(iter(extra))}", s in (400, 404), {"http_status": s, "body": v})
        s, v = self.accept(attacker["token"], inv)
        self.code(rec, (s, v))
        check("attacker holding the invitation token still cannot accept as victim",
              s == 200 and v.get("code") == "invitation_unavailable", v)
        s, v = self.rpc("revoke_coach_athlete_invitation",
                        {"p_invitation_id": inv["id"], "p_idempotency_key": "forge-revoke"}, attacker["token"])
        self.code(rec, (s, v))
        check("attacker cannot revoke another Coach's invitation",
              s == 200 and v.get("code") == "invitation_unavailable", v)
        s, v = self.rpc("create_coach_athlete_invitation",
                        {"p_customer_id": inv["customer"], "p_recipient_email": self.email("forge"),
                         "p_message": None, "p_idempotency_key": "forge-create"}, attacker["token"])
        self.code(rec, (s, v))
        check("attacker cannot invite from another Coach's Customer",
              s == 200 and v.get("code") == "customer_unavailable", v)
        check("forged attempts changed no invitation, mapping or relationship",
              before == self.state()["domain_counts"] and self.inv_status(inv) == "pending")
        check("neither victim nor attacker received a profile",
              self.user_state(victim["id"])["athlete_profiles"] == 0
              and self.user_state(attacker["id"])["athlete_profiles"] == 0)
        s, v = self.accept(victim["token"], inv)
        check("victim can still accept with own session", s == 200 and v.get("code") == "accepted", v)
        check("Coach identity remains the original JWT subject",
              self.db.sql(f"SELECT coach_user_id FROM public.coach_athlete_invitations WHERE id={q(inv['id'])};") == c["id"])
        rec["error_code"] = None


TESTS = [
    ("GOTRUE-01", "Signup creates an Auth user", "t01", "new users through default GoTrue"),
    ("GOTRUE-02", "Email verification through the local mail sink", "t02", "new user through strict GoTrue"),
    ("GOTRUE-03", "Login and session issuance", "t03", "verified user"),
    ("GOTRUE-04", "JWT claims, auth.uid() and Auth context helper", "t04", "authenticated Coach"),
    ("GOTRUE-05", "Verified and unverified email", "t05", "unverified then verified athlete"),
    ("GOTRUE-06", "Email normalization, alias and mismatch", "t06", "athlete, alias, other athlete"),
    ("GOTRUE-07", "Expired and invalid tokens", "t07", "expired, forged and malformed tokens"),
    ("GOTRUE-08", "Logout and session invalidation", "t08", "authenticated user logging out"),
    ("GOTRUE-09", "RPC invocation with real JWTs and anonymous denial", "t09", "Coach, two athletes, anonymous"),
    ("GOTRUE-10", "Identity cannot be forged through request payload", "t10", "attacker and victim athletes"),
]


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--db-url", required=True)
    ap.add_argument("--runtime-root", required=True)
    ap.add_argument("--cli", required=True)
    ap.add_argument("--evidence-dir", required=True, type=Path)
    args = ap.parse_args()
    db = Db(args.db_url)
    ev = Evidence(args.evidence_dir, "gotrue-integration", "scripts/rti-02/gotrue-integration.py", db)
    suite = None
    setup_error = None
    try:
        cleanup_users(db, PATTERN)
        suite = Suite(args)
        try:
            suite.strict.start()
        except Exception as exc:  # noqa: BLE001
            setup_error = f"strict GoTrue setup failed: {exc}"
        ev.runtime.update(suite.strict.info)
        for sid, title, method, context in TESTS:
            def run(check, rec, method=method):
                if setup_error and method in ("t02", "t05"):
                    raise Blocked(setup_error)
                getattr(suite, method)(check, rec)
            ev.run(sid, title, run, context, suite.state)
    finally:
        if suite is not None:
            suite.strict.stop()
        try:
            cleanup_users(db, PATTERN)
        except Exception as exc:  # noqa: BLE001
            print(f"cleanup failed: {exc}", file=sys.stderr)
            return 1
    return ev.exit_code()


if __name__ == "__main__":
    sys.exit(main())
