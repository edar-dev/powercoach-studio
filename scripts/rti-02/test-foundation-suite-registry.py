#!/usr/bin/env python3
"""Contract tests for the CA-02 Foundation and CA-03/CA-04 mandatory suite registry."""
import importlib.util
import json
import tempfile
import unittest
from pathlib import Path

MODULE_PATH = Path(__file__).with_name("foundation-suite-registry.py")
SPEC = importlib.util.spec_from_file_location("foundation_suite_registry", MODULE_PATH)
REGISTRY = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(REGISTRY)
REQUIRED_SUITES = REGISTRY.REQUIRED_SUITES
CA34_SUITES = REGISTRY.CA34_SUITES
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


class RegistryContractTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.evidence = Path(self.temp.name)
        self.suites = [
            {"suite_id": suite_id, "status": "Pass", "evidence_artifact": f"{suite_id.lower()}.json"}
            for suite_id in REQUIRED_SUITES
        ]
        for item in self.suites:
            body = ca34_artifact(item["suite_id"]) if item["suite_id"] in CA34_SUITES else {}
            self.write(item["evidence_artifact"], body)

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


if __name__ == "__main__":
    unittest.main(verbosity=2)
