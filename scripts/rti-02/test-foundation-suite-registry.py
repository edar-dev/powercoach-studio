#!/usr/bin/env python3
"""Contract tests for the mandatory suite registry, the TAP evidence converter and the evidence index."""
import argparse
import datetime as dt
import importlib.util
import json
import os
import platform
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

MODULE_PATH = Path(__file__).with_name("foundation-suite-registry.py")
SPEC = importlib.util.spec_from_file_location("foundation_suite_registry", MODULE_PATH)
REGISTRY = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(REGISTRY)
REQUIRED_SUITES = REGISTRY.REQUIRED_SUITES
CA34_SUITES = REGISTRY.CA34_SUITES
CA09_SUITES = REGISTRY.CA09_SUITES
CRITICAL_RLS_SUITES = REGISTRY.CRITICAL_RLS_SUITES
FOUNDATION_SUITES = REGISTRY.FOUNDATION_SUITES
RegistryError = REGISTRY.RegistryError
evaluate = REGISTRY.evaluate
COMMIT, PR_HEAD, OTHER = "0" * 40, "a" * 40, "1" * 40

# Pinned independently of the registry: (suites, gate family, owner, requirement).
EXPECTED_OWNERSHIP = (
    (("FND-01", "FND-02", "FND-03", "FND-04"), "foundation", "PR #360", "mandatory"),
    (("CA34-SCHEMA", "CA34-IDENTITY", "CA34-PRIVILEGE", "CA34-INVITATION", "CA34-ACCEPTANCE", "CA34-MAPPING",
      "CA34-BLOCK", "CA34-IDEMPOTENCY", "CA34-ATOMICITY", "CA34-CONCURRENCY"),
     "coach-athlete", "PR #360", "mandatory"),
    (("CA09-PRODUCER", "CA09-DELIVERY", "CA09-INBOX", "CA09-SECURITY", "CA09-WORKER", "CA09-CONCURRENCY",
      "CA09-EDGE"), "ca-09", "CA-09", "mandatory"),
    (("OUTBOX-01", "OUTBOX-08"), "outbox-producer", "PR #360", "mandatory"),
    (("OUTBOX-02", "OUTBOX-03", "OUTBOX-04", "OUTBOX-05", "OUTBOX-06", "OUTBOX-07"),
     "outbox-delivery", "CA-09", "mandatory"),
    (("GOTRUE-01", "GOTRUE-02", "GOTRUE-03", "GOTRUE-04", "GOTRUE-05", "GOTRUE-06", "GOTRUE-07", "GOTRUE-08",
      "GOTRUE-09", "GOTRUE-10"), "gotrue", "PR #360", "mandatory"),
    (("RLS-T01", "RLS-T02", "RLS-T03", "RLS-T04"), "critical-rls-rollout", "PR #361", "deferred"),
    (("CRLS-BASELINE", "CRLS-01", "CRLS-02", "CRLS-03", "CRLS-04", "CRLS-05", "CRLS-06", "CRLS-07", "CRLS-08",
      "CRLS-09", "CRLS-10", "CRLS-11", "CRLS-12"), "critical-rls", "PR #361", "mandatory"),
)


def ca34_artifact(suite_id, status="Pass", tests=None):
    tests = tests if tests is not None else [{"n": 1, "ok": True, "description": "[ID-001] x", "test_ids": ["ID-001"]}]
    passed = sum(t["ok"] for t in tests)
    return {
        "suite_id": suite_id, "status": status, "commit_sha": COMMIT, "pr_head_sha": PR_HEAD,
        "runtime": {"postgres_server_version": "17.12"},
        "started_at": "2026-12-26T00:00:00Z", "finished_at": "2026-12-26T00:00:01Z",
        "planned": len(tests), "executed": len(tests), "passed": passed, "failed": len(tests) - passed,
        "tests": tests, "covered_test_ids": sorted({i for t in tests for i in t["test_ids"]}),
        "evidence_log": f"{suite_id.lower()}.log",
    }


def ca09_artifact(suite_id, status="Pass", tests=None):
    tests = tests if tests is not None else [
        {"n": 1, "ok": True, "description": "x", "test_ids": list(REGISTRY.CA09_TEST_IDS)}]
    return ca34_artifact(suite_id, status, tests)


def final_artifact(suite_id, status="Pass"):
    test = {
        "n": 1, "id": suite_id, "ok": status == "Pass", "status": status,
        "description": f"[{suite_id}] x", "test_ids": [suite_id],
        "user_context": "synthetic user", "error_code": None,
        "final_db_state": {"count": 0}, "assertions": [{"name": "x", "ok": True}],
    }
    if status == "Blocked":
        test["reason"] = "owner decision required"
    return ca34_artifact(suite_id, status=status, tests=[test])


def crls_artifact(suite_id, status="Pass", tests=None):
    tests = tests if tests is not None else [
        {"n": 1, "ok": status == "Pass", "description": "x", "test_ids": [suite_id]}]
    body = ca34_artifact(suite_id, status, tests)
    body.update(error=None if status == "Pass" else "x", covered_test_ids=[suite_id] if status == "Pass" else [])
    return body


def foundation_artifact(suite_id, status="Pass"):
    if suite_id == "FND-04":
        return ca34_artifact(suite_id, status)
    body = {"suite_id": suite_id, "commit_sha": COMMIT, "pr_head_sha": PR_HEAD}
    return body if suite_id == "FND-01" else {**body, "status": status, "evidence_log": f"{suite_id.lower()}.log"}


def artifact(suite_id, status="Pass"):
    if suite_id in FOUNDATION_SUITES:
        return foundation_artifact(suite_id, status)
    if suite_id in CA09_SUITES:
        return ca09_artifact(suite_id, status)
    if suite_id in CRITICAL_RLS_SUITES:
        return crls_artifact(suite_id, status)
    if suite_id in REGISTRY.FINAL_SUITES:
        return final_artifact(suite_id, status)
    return ca34_artifact(suite_id, status)


class RegistryContractTests(unittest.TestCase):
    def setUp(self):
        env = mock.patch.dict(os.environ, {"RTI02_COMMIT_SHA": COMMIT, "RTI02_PR_HEAD_SHA": PR_HEAD})
        env.start()
        self.addCleanup(env.stop)
        self.temp = tempfile.TemporaryDirectory()
        self.evidence = Path(self.temp.name)
        self.suites = []
        for ids, gate_family, owner, requirement in EXPECTED_OWNERSHIP:
            status = "Blocked" if requirement == "deferred" else "Pass"
            for suite_id in ids:
                self.suites.append({"suite_id": suite_id, "status": status, "owner": owner,
                                    "gate_family": gate_family, "requirement": requirement,
                                    "evidence_artifact": f"{suite_id.lower()}.json"})
                (self.evidence / f"{suite_id.lower()}.log").write_text("executed\n", encoding="utf-8")
                self.write(f"{suite_id.lower()}.json", artifact(suite_id, status))

    def tearDown(self):
        self.temp.cleanup()

    def write(self, name, body):
        (self.evidence / name).write_text(json.dumps(body) + "\n", encoding="utf-8")

    def payload(self, suites=None):
        return {"commit_sha": COMMIT, "pr_head_sha": PR_HEAD,
                "mandatory_suites": self.suites if suites is None else suites}

    def changed(self, suite_id, **fields):
        out = [dict(x) for x in self.suites]
        for item in out:
            if item["suite_id"] == suite_id:
                item.update(fields)
        return out

    def item(self, result, suite_id):
        return next(s for s in result["mandatory_suites"] if s["suite_id"] == suite_id)

    def test_all_required_suites_with_evidence_pass(self):
        result = evaluate(self.payload(), self.evidence)
        self.assertEqual(result["overall_status"], "Pass")
        self.assertEqual(result["foundation_overall"], "Pass")
        self.assertEqual(result["ca34_overall"], "Pass")
        self.assertEqual(result["ca09_overall"], "Pass")
        self.assertEqual(result["outbox_delivery_overall"], "Pass")
        self.assertEqual(result["critical_rls_overall"], "Pass")
        self.assertEqual(result["ca09_uncovered_test_ids"], [])
        self.assertEqual((result["commit_sha"], result["pr_head_sha"]), (COMMIT, PR_HEAD))
        self.assertEqual([x["suite_id"] for x in result["mandatory_suites"]], list(REQUIRED_SUITES))

    def test_every_suite_has_its_pinned_owner_family_and_requirement(self):
        expected = [(suite_id, gate_family, owner, requirement)
                    for ids, gate_family, owner, requirement in EXPECTED_OWNERSHIP for suite_id in ids]
        actual = [(s.suite_id, s.gate_family, s.owner, s.requirement) for s in REGISTRY.SUITES]
        self.assertEqual(actual, expected)
        self.assertEqual(len(actual), len({s.suite_id for s in REGISTRY.SUITES}))
        self.assertEqual(len(REGISTRY.MANDATORY_SUITES), 52)
        self.assertEqual(len(REGISTRY.DEFERRED_SUITES), 4)
        self.assertEqual(REGISTRY.NOT_APPLICABLE_SUITES, ())
        self.assertEqual(len(REQUIRED_SUITES), 56)

    def test_changed_or_missing_ownership_is_rejected(self):
        for suite_id in ("FND-01", "CA34-BLOCK", "CA09-EDGE", "OUTBOX-02", "GOTRUE-01", "RLS-T01", "CRLS-01"):
            for field in ("owner", "gate_family", "requirement"):
                for value in ("someone else", None):
                    with self.subTest(suite_id=suite_id, field=field, value=value):
                        with self.assertRaisesRegex(RegistryError, f"{suite_id} {field} is"):
                            evaluate(self.payload(self.changed(suite_id, **{field: value})), self.evidence)

    def test_invalid_registry_definition_is_rejected(self):
        suites = REGISTRY.SUITES
        for name, changed, message in (
                ("duplicate", suites + (suites[0],), "more than once"),
                ("requirement", (suites[0]._replace(requirement="optional"),) + suites[1:], "invalid requirement"),
                ("owner", (suites[0]._replace(owner=""),) + suites[1:], "needs an owner"),
                ("family", (suites[0]._replace(gate_family="other"),) + suites[1:], "known gate family")):
            with self.subTest(name=name):
                with self.assertRaisesRegex(RegistryError, message):
                    evaluate(self.payload(), self.evidence, suites=changed)

    def test_not_applicable_suite_is_listed_and_cannot_be_submitted(self):
        suites = tuple(s._replace(requirement="not-applicable") if s.suite_id == "CRLS-01" else s
                       for s in REGISTRY.SUITES)
        with self.assertRaisesRegex(RegistryError, "CRLS-01 is not applicable to this gate"):
            evaluate(self.payload(), self.evidence, suites=suites)
        without = [s for s in self.suites if s["suite_id"] != "CRLS-01"]
        result = evaluate(self.payload(without), self.evidence, suites=suites)
        self.assertEqual(result["not_applicable_suites"], ["CRLS-01"])
        self.assertNotIn("CRLS-01", [s["suite_id"] for s in result["mandatory_suites"]])

    def test_each_missing_suite_is_rejected(self):
        for suite_id in REQUIRED_SUITES:
            with self.subTest(suite_id=suite_id):
                without = [s for s in self.suites if s["suite_id"] != suite_id]
                with self.assertRaisesRegex(RegistryError, f"missing mandatory suites: {suite_id}$"):
                    evaluate(self.payload(without), self.evidence)

    def test_each_duplicate_suite_is_rejected(self):
        for item in self.suites:
            with self.subTest(suite_id=item["suite_id"]):
                with self.assertRaisesRegex(RegistryError, "duplicate mandatory suite: " + item["suite_id"]):
                    evaluate(self.payload(self.suites + [item]), self.evidence)

    def test_two_suites_cannot_share_one_artifact(self):
        with self.assertRaisesRegex(RegistryError, "CRLS-01 and CA09-EDGE declare the same evidence_artifact"):
            evaluate(self.payload(self.changed("CRLS-01", evidence_artifact="ca09-edge.json")), self.evidence)

    def test_each_mandatory_pass_without_an_artifact_is_rejected(self):
        for suite_id in REGISTRY.MANDATORY_SUITES:
            with self.subTest(suite_id=suite_id):
                (self.evidence / f"{suite_id.lower()}.json").unlink()
                with self.assertRaisesRegex(RegistryError, suite_id + " is Pass but evidence artifact is missing"):
                    evaluate(self.payload(), self.evidence)
                self.write(f"{suite_id.lower()}.json", artifact(suite_id))

    def test_each_mandatory_pass_with_a_missing_or_empty_log_is_rejected(self):
        for suite_id in REGISTRY.MANDATORY_SUITES:
            if suite_id == "FND-01":  # The runtime manifest has no log.
                continue
            log = self.evidence / f"{suite_id.lower()}.log"
            with self.subTest(suite_id=suite_id):
                log.write_text("", encoding="utf-8")
                with self.assertRaisesRegex(RegistryError, suite_id + " is Pass but .*evidence log is missing"):
                    evaluate(self.payload(), self.evidence)
                log.write_text("executed\n", encoding="utf-8")

    def test_stale_or_foreign_evidence_is_rejected_for_every_mandatory_suite(self):
        for suite_id in REGISTRY.MANDATORY_SUITES:
            for field, value in (("commit_sha", OTHER), ("commit_sha", None), ("pr_head_sha", OTHER),
                                 ("pr_head_sha", ""), ("suite_id", "OTHER-01")):
                with self.subTest(suite_id=suite_id, field=field, value=value):
                    body = artifact(suite_id)
                    body[field] = value
                    self.write(f"{suite_id.lower()}.json", body)
                    with self.assertRaisesRegex(RegistryError, f"{suite_id} is Pass but .*{field}"):
                        evaluate(self.payload(), self.evidence)
            self.write(f"{suite_id.lower()}.json", artifact(suite_id))

    def test_stale_deferred_evidence_fails(self):
        self.write("rls-t01.json", {**final_artifact("RLS-T01", "Blocked"), "commit_sha": OTHER})
        result = evaluate(self.payload(), self.evidence)
        self.assertEqual(self.item(result, "RLS-T01")["gate_disposition"], "failed")
        self.assertEqual(result["overall_status"], "Blocked")

    def test_unknown_run_identity_is_rejected(self):
        for name in ("RTI02_COMMIT_SHA", "RTI02_PR_HEAD_SHA"):
            for value in ("", "abc123"):
                with self.subTest(name=name, value=value), mock.patch.dict(os.environ, {name: value}):
                    with self.assertRaisesRegex(RegistryError, name):
                        evaluate(self.payload(), self.evidence)

    def test_registry_input_from_another_run_is_rejected(self):
        for field in ("commit_sha", "pr_head_sha"):
            for value in (OTHER, None):
                with self.subTest(field=field, value=value):
                    with self.assertRaisesRegex(RegistryError, "registry input does not belong"):
                        evaluate({**self.payload(), field: value}, self.evidence)

    def test_one_failure_in_any_family_blocks_only_that_family_and_the_aggregate(self):
        keys = {"foundation": "foundation_overall", "coach-athlete": "ca34_overall", "ca-09": "ca09_overall",
                "outbox-producer": "outbox_producer_overall", "outbox-delivery": "outbox_delivery_overall",
                "gotrue": "gotrue_overall", "critical-rls": "critical_rls_overall"}
        for suite in REGISTRY.SUITES:
            if suite.requirement != "mandatory":
                continue
            name = f"{suite.suite_id.lower()}.json"
            for status in ("Fail", "Blocked", "Partial", "Not Run"):
                with self.subTest(suite_id=suite.suite_id, status=status):
                    self.write(name, artifact(suite.suite_id, status))
                    result = evaluate(self.payload(self.changed(suite.suite_id, status=status)), self.evidence)
                    self.assertEqual(result["overall_status"], "Blocked")
                    self.assertEqual(result["unexpected_failure_suites"], [suite.suite_id])
                    self.assertEqual(self.item(result, suite.suite_id)["effective_status"], status)
                    self.assertEqual({k: result[k] for k in keys.values()},
                                     {k: "Blocked" if k == keys[suite.gate_family] else "Pass"
                                      for k in keys.values()})
            self.write(name, artifact(suite.suite_id))

    def test_failures_in_several_families_are_all_reported(self):
        failed = ("CA34-BLOCK", "CA09-EDGE", "CRLS-05")
        suites = [dict(s, status="Fail") if s["suite_id"] in failed else s for s in self.suites]
        for suite_id in failed:
            self.write(f"{suite_id.lower()}.json", artifact(suite_id, "Fail"))
        result = evaluate(self.payload(suites), self.evidence)
        self.assertEqual(result["unexpected_failure_suites"], list(failed))
        self.assertEqual(
            [result[k] for k in ("foundation_overall", "ca34_overall", "ca09_overall", "critical_rls_overall")],
            ["Pass", "Blocked", "Blocked", "Blocked"])

    def test_skipped_and_todo_tests_are_never_pass(self):
        markers = {
            "skip directive": {"description": "x # SKIP reason"},
            "todo directive": {"description": "x # TODO later"},
            "skipped flag": {"skipped": True},
            "todo flag": {"todo": True},
            "skipped status": {"status": "Skipped"},
            "skipped check": {"checks": [{"name": "x", "ok": True, "skipped": True}]},
        }
        for suite_id in ("FND-04", "CA34-BLOCK", "CA09-WORKER", "OUTBOX-02", "GOTRUE-01", "CRLS-03"):
            for name, marker in markers.items():
                with self.subTest(suite_id=suite_id, name=name):
                    body = artifact(suite_id)
                    body["tests"][0].update(marker)
                    self.write(f"{suite_id.lower()}.json", body)
                    with self.assertRaisesRegex(RegistryError, suite_id + " is Pass but .*skipped or TODO"):
                        evaluate(self.payload(), self.evidence)
            self.write(f"{suite_id.lower()}.json", artifact(suite_id))

    def test_critical_rls_pass_with_invalid_evidence_is_rejected(self):
        mutations = {
            "partial": lambda d: d.update(planned=9),
            "failed assertion": lambda d: d["tests"][0].update(ok=False),
            "nothing executed": lambda d: d.update(tests=[], planned=0, executed=0, passed=0),
            "error recorded": lambda d: d.update(error="x"),
            "other coverage": lambda d: d.update(covered_test_ids=["CRLS-04"]),
            "no runtime": lambda d: d.update(runtime={}),
            "unsafe log": lambda d: d.update(evidence_log="../outside.log"),
        }
        for name, mutate in mutations.items():
            with self.subTest(name=name):
                body = crls_artifact("CRLS-03")
                mutate(body)
                self.write("crls-03.json", body)
                with self.assertRaisesRegex(RegistryError, "CRLS-03 is Pass but its evidence is inconsistent"):
                    evaluate(self.payload(), self.evidence)

    def test_foundation_scope_accepts_only_foundation_suites(self):
        foundation = [s for s in self.suites if s["suite_id"] in FOUNDATION_SUITES]
        result = evaluate(self.payload(foundation), self.evidence, scope="foundation")
        self.assertEqual((result["scope"], result["overall_status"]), ("foundation", "Pass"))
        self.assertEqual(result["critical_rls_overall"], "Not Evaluated")
        with self.assertRaisesRegex(RegistryError, "unknown mandatory suite: CA34-SCHEMA"):
            evaluate(self.payload(), self.evidence, scope="foundation")
        with self.assertRaisesRegex(RegistryError, "missing mandatory suites: FND-04"):
            evaluate(self.payload(foundation[:-1]), self.evidence, scope="foundation")
        # A Foundation result never stands in for the complete gate.
        with self.assertRaisesRegex(RegistryError, "missing mandatory suites: CA34-SCHEMA"):
            evaluate(self.payload(foundation), self.evidence)

    def run_cli(self, suites):
        self.write("input.json", self.payload(suites))
        return subprocess.run(
            [sys.executable, str(MODULE_PATH), "--input", str(self.evidence / "input.json"), "--output",
             str(self.evidence / "result.json"), "--evidence-dir", str(self.evidence)],
            capture_output=True, text=True, check=False).returncode

    def test_cli_exit_codes_and_rejected_input_removes_an_earlier_result(self):
        result = self.evidence / "result.json"
        self.assertEqual(self.run_cli(self.suites), 0)
        self.assertEqual(json.loads(result.read_text(encoding="utf-8"))["overall_status"], "Pass")
        self.write("crls-05.json", crls_artifact("CRLS-05", "Fail"))
        self.assertEqual(self.run_cli(self.changed("CRLS-05", status="Fail")), 1)
        self.assertEqual(json.loads(result.read_text(encoding="utf-8"))["critical_rls_overall"], "Blocked")
        self.assertEqual(self.run_cli(self.suites[:-1]), 2)
        self.assertFalse(result.exists())

    def test_evidence_index_names_the_commit_and_rejects_another_one(self):
        def index(since=0):
            return subprocess.run(
                [sys.executable, str(MODULE_PATH.with_name("index-evidence.py")), "--evidence-dir",
                 str(self.evidence), "--since", str(since), "--tracked-worktree", "clean"],
                capture_output=True, text=True, check=False).returncode

        self.assertEqual(index(), 0)
        value = json.loads((self.evidence / "evidence-index.json").read_text(encoding="utf-8"))
        self.assertEqual((value["commit_sha"], value["pr_head_sha"]), (COMMIT, PR_HEAD))
        self.assertEqual({f["file"] for f in value["files"]},
                         {p.name for p in self.evidence.iterdir()} - {"evidence-index.json"})
        self.write("crls-01.json", {**crls_artifact("CRLS-01"), "commit_sha": OTHER})
        self.assertEqual(index(), 1)
        # An older file is listed, but not claimed for this run.
        os.utime(self.evidence / "crls-01.json", (1, 1))
        self.assertEqual(index(since=2), 0)
        value = json.loads((self.evidence / "evidence-index.json").read_text(encoding="utf-8"))
        self.assertEqual([f["file"] for f in value["files"] if not f["produced_by_this_run"]], ["crls-01.json"])

    def test_missing_suite_is_rejected(self):
        with self.assertRaisesRegex(RegistryError, "missing mandatory suites"):
            evaluate(self.payload(self.suites[:-1]), self.evidence)

    def test_missing_ca34_suite_is_rejected(self):
        without = [s for s in self.suites if s["suite_id"] != "CA34-CONCURRENCY"]
        with self.assertRaisesRegex(RegistryError, "missing mandatory suites: CA34-CONCURRENCY"):
            evaluate(self.payload(without), self.evidence)

    def test_duplicate_suite_is_rejected(self):
        with self.assertRaisesRegex(RegistryError, "duplicate mandatory suite"):
            evaluate(self.payload(self.suites + [self.suites[0]]), self.evidence)

    def test_unknown_suite_is_rejected(self):
        unknown = self.suites + [dict(self.suites[0], suite_id="FND-99", evidence_artifact="unknown.json")]
        with self.assertRaisesRegex(RegistryError, "unknown mandatory suite"):
            evaluate(self.payload(unknown), self.evidence)

    def test_invalid_status_is_rejected(self):
        with self.assertRaisesRegex(RegistryError, "invalid status"):
            evaluate(self.payload(self.changed("FND-01", status="Skipped")), self.evidence)

    def test_non_string_status_is_rejected(self):
        with self.assertRaisesRegex(RegistryError, "invalid status"):
            evaluate(self.payload(self.changed("FND-01", status=["Pass"])), self.evidence)

    def test_pass_without_artifact_is_rejected(self):
        (self.evidence / "fnd-01.json").unlink()
        with self.assertRaisesRegex(RegistryError, "evidence artifact is missing"):
            evaluate(self.payload(), self.evidence)

    def test_symlink_artifact_is_rejected(self):
        outside = self.evidence.parent / "outside-evidence.json"
        outside.write_text("{}\n", encoding="utf-8")
        (self.evidence / "fnd-01.json").unlink()
        (self.evidence / "fnd-01.json").symlink_to(outside)
        with self.assertRaisesRegex(RegistryError, "evidence artifact is missing"):
            evaluate(self.payload(), self.evidence)

    def test_partial_or_not_run_blocks_overall(self):
        changed = self.changed("FND-02", status="Not Run")
        changed = [dict(x, status="Partial") if x["suite_id"] == "FND-03" else x for x in changed]
        self.write("fnd-02.json", foundation_artifact("FND-02", "Not Run"))
        self.write("fnd-03.json", foundation_artifact("FND-03", "Partial"))
        result = evaluate(self.payload(changed), self.evidence)
        self.assertEqual(result["overall_status"], "Blocked")
        self.assertEqual(result["foundation_overall"], "Blocked")

    def test_unsafe_artifact_path_is_rejected(self):
        with self.assertRaisesRegex(RegistryError, "safe evidence_artifact"):
            evaluate(self.payload(self.changed("FND-01", evidence_artifact="../outside.json")), self.evidence)

    def test_ca34_not_run_is_never_green(self):
        self.write("ca34-concurrency.json", ca34_artifact("CA34-CONCURRENCY", status="Not Run", tests=[]))
        result = evaluate(self.payload(self.changed("CA34-CONCURRENCY", status="Not Run")), self.evidence)
        self.assertEqual(result["foundation_overall"], "Pass")
        self.assertEqual(result["ca34_overall"], "Blocked")
        self.assertEqual(result["overall_status"], "Blocked")

    def test_ca34_failed_test_is_fail(self):
        tests = [{"n": 1, "ok": True, "description": "[A] a", "test_ids": ["A"]},
                 {"n": 2, "ok": False, "description": "[B] b", "test_ids": ["B"]}]
        self.write("ca34-block.json", ca34_artifact("CA34-BLOCK", status="Fail", tests=tests))
        result = evaluate(self.payload(self.changed("CA34-BLOCK", status="Fail")), self.evidence)
        block = next(s for s in result["mandatory_suites"] if s["suite_id"] == "CA34-BLOCK")
        self.assertEqual(block["effective_status"], "Fail")
        self.assertEqual(result["overall_status"], "Blocked")

    def test_ca34_pass_with_failing_test_is_rejected(self):
        tests = [{"n": 1, "ok": False, "description": "[A] a", "test_ids": ["A"]}]
        body = ca34_artifact("CA34-BLOCK", tests=tests)
        body["status"] = "Pass"
        self.write("ca34-block.json", body)
        with self.assertRaisesRegex(RegistryError, "CA34-BLOCK is Pass but its evidence is inconsistent"):
            evaluate(self.payload(), self.evidence)

    def test_ca34_pass_with_mismatched_suite_id_is_rejected(self):
        self.write("ca34-block.json", ca34_artifact("CA34-MAPPING"))
        with self.assertRaisesRegex(RegistryError, "does not match CA34-BLOCK"):
            evaluate(self.payload(), self.evidence)

    def test_ca34_pass_with_partial_execution_is_rejected(self):
        body = ca34_artifact("CA34-IDENTITY")
        body["planned"] = 5
        self.write("ca34-identity.json", body)
        with self.assertRaisesRegex(RegistryError, "executed == planned"):
            evaluate(self.payload(), self.evidence)

    def test_ca34_empty_artifact_is_fail(self):
        (self.evidence / "ca34-atomicity.json").write_text("", encoding="utf-8")
        result = evaluate(self.payload(self.changed("CA34-ATOMICITY", status="Fail")), self.evidence)
        atom = next(s for s in result["mandatory_suites"] if s["suite_id"] == "CA34-ATOMICITY")
        self.assertFalse(atom["evidence_present"])
        self.assertEqual(atom["effective_status"], "Fail")

    def test_ca34_invalid_json_with_non_pass_status_is_fail(self):
        (self.evidence / "ca34-mapping.json").write_text("not json\n", encoding="utf-8")
        result = evaluate(self.payload(self.changed("CA34-MAPPING", status="Blocked")), self.evidence)
        mapping = next(s for s in result["mandatory_suites"] if s["suite_id"] == "CA34-MAPPING")
        self.assertEqual(mapping["effective_status"], "Fail")
        self.assertEqual(result["ca34_overall"], "Blocked")

    def test_mandatory_non_pass_statuses_block_overall(self):
        for status in ("Blocked", "Partial", "Not Run", "Fail"):
            with self.subTest(status=status):
                self.write("outbox-01.json", final_artifact("OUTBOX-01", status))
                result = evaluate(self.payload(self.changed("OUTBOX-01", status=status)), self.evidence)
                self.assertEqual(result["overall_status"], "Blocked")
                self.assertEqual(result["outbox_producer_overall"], "Blocked")
                self.assertEqual(result["foundation_overall"], "Pass")
                self.assertEqual(result["ca34_overall"], "Pass")
                expected = "required-but-not-run" if status == "Not Run" else "failed"
                item = next(s for s in result["mandatory_suites"] if s["suite_id"] == "OUTBOX-01")
                self.assertEqual(item["gate_disposition"], expected)

    def test_deferred_blocked_suites_do_not_fail_the_pr_gate(self):
        result = evaluate(self.payload(), self.evidence)
        self.assertEqual(result["overall_status"], "Pass")
        self.assertEqual(result["critical_rls_rollout_overall"], "Deferred")
        self.assertEqual(result["critical_rls_overall"], "Pass")
        self.assertEqual(result["critical_rls_production_remediation"], "Blocked")
        self.assertEqual(result["ca02_final_closure"], "Open")
        self.assertEqual(set(result["deferred_suites"]), set(REGISTRY.DEFERRED_SUITES))
        for suite_id in REGISTRY.DEFERRED_SUITES:
            item = next(s for s in result["mandatory_suites"] if s["suite_id"] == suite_id)
            self.assertEqual(item["effective_status"], "Blocked")
            self.assertEqual(item["gate_disposition"], "deferred")
            self.assertNotEqual(item["effective_status"], "Pass")

    def test_deferred_suite_cannot_be_marked_pass(self):
        for suite_id in REGISTRY.DEFERRED_SUITES:
            with self.subTest(suite_id=suite_id):
                self.write(f"{suite_id.lower()}.json", final_artifact(suite_id, "Pass"))
                with self.assertRaisesRegex(RegistryError, suite_id + " is deferred and cannot be Pass"):
                    evaluate(self.payload(self.changed(suite_id, status="Pass")), self.evidence)
                self.write(f"{suite_id.lower()}.json", final_artifact(suite_id, "Blocked"))

    def test_deferred_suite_left_in_any_other_state_blocks_overall(self):
        for status, disposition in (("Fail", "failed"), ("Not Run", "required-but-not-run")):
            with self.subTest(status=status):
                self.write("rls-t02.json", final_artifact("RLS-T02", status))
                result = evaluate(self.payload(self.changed("RLS-T02", status=status)), self.evidence)
                self.assertEqual(self.item(result, "RLS-T02")["gate_disposition"], disposition)
                self.assertEqual(result["critical_rls_rollout_overall"], "Blocked")
                self.assertEqual(result["overall_status"], "Blocked")

    def test_outbox_delivery_and_ca09_suites_are_mandatory(self):
        for suite_id in REGISTRY.OUTBOX_DELIVERY_SUITES + CA09_SUITES:
            with self.subTest(suite_id=suite_id):
                self.assertIn(suite_id, REGISTRY.MANDATORY_SUITES)
                without = [s for s in self.suites if s["suite_id"] != suite_id]
                with self.assertRaisesRegex(RegistryError, "missing mandatory suites: " + suite_id):
                    evaluate(self.payload(without), self.evidence)

    def test_outbox_delivery_is_never_green_without_a_pass(self):
        for suite_id in REGISTRY.OUTBOX_DELIVERY_SUITES:
            for status in ("Blocked", "Partial", "Not Run", "Fail"):
                with self.subTest(suite_id=suite_id, status=status):
                    name = f"{suite_id.lower()}.json"
                    self.write(name, final_artifact(suite_id, status))
                    result = evaluate(self.payload(self.changed(suite_id, status=status)), self.evidence)
                    self.assertEqual(result["overall_status"], "Blocked")
                    self.assertEqual(result["outbox_delivery_overall"], "Blocked")
                    self.assertIn(suite_id, result["unexpected_failure_suites"])
                    self.write(name, final_artifact(suite_id))

    def test_outbox_delivery_pass_needs_executed_assertions_and_evidence(self):
        for suite_id in REGISTRY.OUTBOX_DELIVERY_SUITES:
            with self.subTest(suite_id=suite_id):
                name = f"{suite_id.lower()}.json"
                body = final_artifact(suite_id)
                body["tests"][0]["assertions"] = []
                self.write(name, body)
                with self.assertRaisesRegex(RegistryError, suite_id + " is Pass but its evidence is inconsistent"):
                    evaluate(self.payload(), self.evidence)
                (self.evidence / name).unlink()
                with self.assertRaisesRegex(RegistryError, suite_id + " is Pass but evidence artifact is missing"):
                    evaluate(self.payload(), self.evidence)
                self.write(name, final_artifact(suite_id))

    def test_ca09_non_pass_statuses_block_overall(self):
        for suite_id in CA09_SUITES:
            for status in ("Blocked", "Partial", "Not Run", "Fail"):
                with self.subTest(suite_id=suite_id, status=status):
                    name = f"{suite_id.lower()}.json"
                    self.write(name, ca09_artifact(suite_id, status))
                    result = evaluate(self.payload(self.changed(suite_id, status=status)), self.evidence)
                    self.assertEqual(result["overall_status"], "Blocked")
                    self.assertEqual(result["ca09_overall"], "Blocked")
                    self.write(name, ca09_artifact(suite_id))

    def test_ca09_pass_with_invalid_evidence_is_rejected(self):
        mutations = {
            "commit": lambda d: d.update(commit_sha="1" * 40),
            "missing log": lambda d: d.update(evidence_log="missing.log"),
            "unsafe log": lambda d: d.update(evidence_log="../outside.log"),
            "partial": lambda d: d.update(planned=9),
            "failed test": lambda d: d["tests"][0].update(ok=False),
            "nothing executed": lambda d: d.update(tests=[], planned=0, executed=0, passed=0),
            "no coverage": lambda d: d.update(covered_test_ids=[]),
        }
        for name, mutate in mutations.items():
            with self.subTest(name=name):
                body = ca09_artifact("CA09-EDGE")
                mutate(body)
                self.write("ca09-edge.json", body)
                with self.assertRaisesRegex(RegistryError, "CA09-EDGE is Pass but its evidence is inconsistent"):
                    evaluate(self.payload(), self.evidence)

    def test_uncovered_ca09_contract_test_blocks_overall(self):
        covered = [t for t in REGISTRY.CA09_TEST_IDS if t != "CA09-T11"]
        for suite_id in CA09_SUITES:
            self.write(f"{suite_id.lower()}.json", ca09_artifact(
                suite_id, tests=[{"n": 1, "ok": True, "description": "x", "test_ids": covered}]))
        result = evaluate(self.payload(), self.evidence)
        self.assertEqual(result["ca09_uncovered_test_ids"], ["CA09-T11"])
        self.assertEqual(result["ca09_overall"], "Blocked")
        self.assertEqual(result["overall_status"], "Blocked")

    def test_tap_report_accepts_only_executed_passing_tests(self):
        cases = {
            "pass": ("1..1\nok 1 - [A] a\n", 0, "Pass"),
            "deno skip": ("ok 1 - [A] a # SKIP\n1..1\n", 0, "Fail"),
            "pgtap skip": ("1..1\nok 1 # SKIP reason\n", 0, "Fail"),
            "todo": ("1..1\nok 1 - [A] a # TODO later\n", 0, "Fail"),
            "failure": ("1..1\nnot ok 1 - [A] a\n", 0, "Fail"),
            "short plan": ("1..2\nok 1 - [A] a\n", 0, "Fail"),
            "runner error": ("1..1\nok 1 - [A] a\n", 1, "Fail"),
            "no output": ("", 0, "Fail"),
        }
        for name, (tap, code, expected) in cases.items():
            with self.subTest(name=name):
                (self.evidence / "x.tap").write_text(tap, encoding="utf-8")
                proc = subprocess.run(
                    [sys.executable, str(MODULE_PATH.with_name("ca34-tap-report.py")), "--suite-id", "CA09-WORKER",
                     "--suite-file", str(MODULE_PATH), "--repo-root", str(MODULE_PATH.parent), "--tap",
                     str(self.evidence / "x.tap"), "--exit-code", str(code), "--out", str(self.evidence / "x.json"),
                     "--log-name", "x.log", "--started-at", "2026-12-29T00:00:00Z"], capture_output=True, text=True, check=False)
                status = json.loads((self.evidence / "x.json").read_text(encoding="utf-8"))["status"]
                self.assertEqual(status, expected)
                self.assertEqual(proc.returncode == 0, expected == "Pass")

    def test_gate_dispositions_are_documented(self):
        self.assertEqual(
            REGISTRY.GATE_DISPOSITIONS,
            ("pass", "deferred", "required-but-not-run", "failed", "not-applicable"),
        )

    def test_final_skipped_status_is_rejected(self):
        with self.assertRaisesRegex(RegistryError, "invalid status"):
            evaluate(self.payload(self.changed("GOTRUE-01", status="Skipped")), self.evidence)

    def test_final_missing_evidence_fails(self):
        (self.evidence / "rls-t01.json").unlink()
        result = evaluate(self.payload(self.changed("RLS-T01", status="Blocked")), self.evidence)
        item = next(s for s in result["mandatory_suites"] if s["suite_id"] == "RLS-T01")
        self.assertEqual(item["effective_status"], "Fail")
        self.assertEqual(result["overall_status"], "Blocked")

    def test_final_pass_with_invalid_evidence_is_rejected(self):
        mutations = {
            "commit": lambda d: d.update(commit_sha="1" * 40),
            "no assertions": lambda d: d["tests"][0].update(assertions=[]),
            "failed assertion": lambda d: d["tests"][0].update(assertions=[{"name": "x", "ok": False}]),
            "no state": lambda d: d["tests"][0].update(final_db_state=None),
            "no context": lambda d: d["tests"][0].update(user_context=""),
            "no error field": lambda d: d["tests"][0].pop("error_code"),
            "wrong id": lambda d: d["tests"][0].update(id="GOTRUE-02"),
            "unsafe log": lambda d: d.update(evidence_log="../outside.log"),
            "missing log": lambda d: d.update(evidence_log="missing.log"),
        }
        for name, mutate in mutations.items():
            with self.subTest(name=name):
                body = final_artifact("GOTRUE-01")
                mutate(body)
                self.write("gotrue-01.json", body)
                with self.assertRaisesRegex(RegistryError, "GOTRUE-01 is Pass but its evidence is inconsistent"):
                    evaluate(self.payload(), self.evidence)

    def test_blocked_final_suite_requires_reason(self):
        body = final_artifact("RLS-T02", "Blocked")
        body["tests"][0].pop("reason")
        self.write("rls-t02.json", body)
        result = evaluate(self.payload(self.changed("RLS-T02", status="Blocked")), self.evidence)
        item = next(s for s in result["mandatory_suites"] if s["suite_id"] == "RLS-T02")
        self.assertEqual(item["effective_status"], "Fail")


class RecordingResult(unittest.TextTestResult):
    """Text result that also keeps one record per executed test."""

    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        self.passed_ids = set()
        self.started = []

    def startTest(self, test):
        super().startTest(test)
        self.started.append(test.id().rpartition(".")[2])

    def addSuccess(self, test):
        super().addSuccess(test)
        self.passed_ids.add(test.id().rpartition(".")[2])


def main() -> int:
    """Runs the contract tests. A skipped or expected-failure test makes the run fail."""
    parser = argparse.ArgumentParser()
    parser.add_argument("--evidence", type=Path, help="write the FND-04 evidence artifact here")
    parser.add_argument("--log-name", default="fnd04-registry-tests.log")
    args = parser.parse_args()
    started_at = dt.datetime.now(dt.timezone.utc).isoformat(timespec="milliseconds")
    suite = unittest.defaultTestLoader.loadTestsFromModule(sys.modules[__name__])
    planned = suite.countTestCases()
    result = unittest.TextTestRunner(verbosity=2, resultclass=RecordingResult).run(suite)
    tests = [{"n": n, "ok": name in result.passed_ids, "description": name, "test_ids": ["CA09-T16"]}
             for n, name in enumerate(result.started, 1)]
    passed = sum(t["ok"] for t in tests)
    ok = result.wasSuccessful() and planned > 0 and passed == len(tests) == planned
    if args.evidence:
        args.evidence.write_text(json.dumps({
            "suite_id": "FND-04", "suite_kind": "registry-contract", "status": "Pass" if ok else "Fail",
            "commit_sha": os.environ.get("RTI02_COMMIT_SHA", ""),
            "pr_head_sha": os.environ.get("RTI02_PR_HEAD_SHA", ""),
            "runtime": {"python_version": platform.python_version()},
            "started_at": started_at,
            "finished_at": dt.datetime.now(dt.timezone.utc).isoformat(timespec="milliseconds"),
            "planned": planned, "executed": len(tests), "passed": passed, "failed": len(tests) - passed,
            "skipped": len(result.skipped), "tests": tests, "covered_test_ids": ["CA09-T16"],
            "evidence_log": args.log_name,
        }, indent=2) + "\n", encoding="utf-8")
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
