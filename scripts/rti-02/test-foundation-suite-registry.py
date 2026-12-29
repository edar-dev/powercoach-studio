#!/usr/bin/env python3
"""Contract tests for the mandatory suite registry and the TAP evidence converter."""
import importlib.util
import json
import os
import subprocess
import sys
import tempfile
from unittest import mock
import unittest
from pathlib import Path

MODULE_PATH = Path(__file__).with_name("foundation-suite-registry.py")
SPEC = importlib.util.spec_from_file_location("foundation_suite_registry", MODULE_PATH)
REGISTRY = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(REGISTRY)
REQUIRED_SUITES = REGISTRY.REQUIRED_SUITES
CA34_SUITES = REGISTRY.CA34_SUITES
CA09_SUITES = REGISTRY.CA09_SUITES
FOUNDATION_SUITES = REGISTRY.FOUNDATION_SUITES
RegistryError = REGISTRY.RegistryError
evaluate = REGISTRY.evaluate


def ca34_artifact(suite_id, status="Pass", tests=None):
    tests = tests if tests is not None else [{"n": 1, "ok": True, "description": "[ID-001] x", "test_ids": ["ID-001"]}]
    passed = sum(t["ok"] for t in tests)
    return {
        "suite_id": suite_id, "status": status, "commit_sha": "0" * 40,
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


class RegistryContractTests(unittest.TestCase):
    def setUp(self):
        env = mock.patch.dict(os.environ, {"RTI02_COMMIT_SHA": "0" * 40})
        env.start()
        self.addCleanup(env.stop)
        self.temp = tempfile.TemporaryDirectory()
        self.evidence = Path(self.temp.name)
        self.suites = []
        for suite_id in REQUIRED_SUITES:
            deferred = suite_id in REGISTRY.DEFERRED_SUITES
            status = "Blocked" if deferred else "Pass"
            self.suites.append({"suite_id": suite_id, "status": status,
                                "evidence_artifact": f"{suite_id.lower()}.json"})
            body = ca34_artifact(suite_id) if suite_id in CA34_SUITES else {}
            if suite_id in CA09_SUITES:
                body = ca09_artifact(suite_id)
                (self.evidence / body["evidence_log"]).write_text("executed\n", encoding="utf-8")
            if suite_id in REGISTRY.FINAL_SUITES:
                body = final_artifact(suite_id, status)
                (self.evidence / body["evidence_log"]).write_text("executed\n", encoding="utf-8")
            self.write(f"{suite_id.lower()}.json", body)

    def tearDown(self):
        self.temp.cleanup()

    def write(self, name, body):
        (self.evidence / name).write_text(json.dumps(body) + "\n", encoding="utf-8")

    def payload(self, suites=None):
        return {"mandatory_suites": self.suites if suites is None else suites}

    def changed(self, suite_id, **fields):
        out = [dict(x) for x in self.suites]
        for item in out:
            if item["suite_id"] == suite_id:
                item.update(fields)
        return out

    def test_all_required_suites_with_evidence_pass(self):
        result = evaluate(self.payload(), self.evidence)
        self.assertEqual(result["overall_status"], "Pass")
        self.assertEqual(result["foundation_overall"], "Pass")
        self.assertEqual(result["ca34_overall"], "Pass")
        self.assertEqual(result["ca09_overall"], "Pass")
        self.assertEqual(result["outbox_delivery_overall"], "Pass")
        self.assertEqual(result["ca09_uncovered_test_ids"], [])
        self.assertEqual([x["suite_id"] for x in result["mandatory_suites"]], list(REQUIRED_SUITES))

    def test_required_suite_ids_are_stable(self):
        self.assertEqual(FOUNDATION_SUITES, ("FND-01", "FND-02", "FND-03", "FND-04"))
        for suite_id in ("CA34-SCHEMA", "CA34-IDENTITY", "CA34-INVITATION", "CA34-ACCEPTANCE", "CA34-MAPPING",
                         "CA34-BLOCK", "CA34-IDEMPOTENCY", "CA34-ATOMICITY", "CA34-CONCURRENCY", "CA34-PRIVILEGE"):
            self.assertIn(suite_id, CA34_SUITES)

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
        unknown = self.suites + [{"suite_id": "FND-99", "status": "Pass", "evidence_artifact": "unknown.json"}]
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


    def test_final_verification_ids_are_stable(self):
        self.assertEqual(len(REGISTRY.OUTBOX_SUITES), 8)
        self.assertEqual(len(REGISTRY.GOTRUE_SUITES), 10)
        self.assertEqual(REGISTRY.RLS_SUITES, ("RLS-T01", "RLS-T02", "RLS-T03", "RLS-T04"))
        self.assertEqual(len(REGISTRY.MANDATORY_SUITES), 39)
        self.assertEqual(len(REGISTRY.DEFERRED_SUITES), 4)
        self.assertEqual(len(REQUIRED_SUITES), 43)

    def test_each_final_suite_is_mandatory(self):
        for suite_id in REGISTRY.FINAL_SUITES:
            with self.subTest(suite_id=suite_id):
                without = [s for s in self.suites if s["suite_id"] != suite_id]
                with self.assertRaisesRegex(RegistryError, "missing mandatory suites: " + suite_id):
                    evaluate(self.payload(without), self.evidence)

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
        self.assertEqual(result["critical_rls_overall"], "Deferred")
        self.assertEqual(result["ca02_final_closure"], "Open")
        self.assertEqual(set(result["deferred_suites"]), set(REGISTRY.DEFERRED_SUITES))
        for suite_id in REGISTRY.DEFERRED_SUITES:
            item = next(s for s in result["mandatory_suites"] if s["suite_id"] == suite_id)
            self.assertEqual(item["effective_status"], "Blocked")
            self.assertEqual(item["gate_disposition"], "deferred")
            self.assertNotEqual(item["effective_status"], "Pass")

    def test_deferred_suite_cannot_be_marked_pass(self):
        self.write("rls-t01.json", final_artifact("RLS-T01", "Pass"))
        with self.assertRaisesRegex(RegistryError, "RLS-T01 is deferred and cannot be Pass"):
            evaluate(self.payload(self.changed("RLS-T01", status="Pass")), self.evidence)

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

    def test_not_applicable_suite_is_rejected(self):
        suites = self.suites + [{"suite_id": "CRLS-01", "status": "Pass", "evidence_artifact": "crls-01.json"}]
        with self.assertRaisesRegex(RegistryError, "CRLS-01 is not applicable to this gate"):
            evaluate(self.payload(suites), self.evidence)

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


if __name__ == "__main__":
    unittest.main(verbosity=2)
