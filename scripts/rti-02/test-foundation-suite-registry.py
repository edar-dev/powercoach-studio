#!/usr/bin/env python3
"""Contract tests for the CA-02 Foundation suite registry."""
import importlib.util
import tempfile
import unittest
from pathlib import Path

MODULE_PATH = Path(__file__).with_name("foundation-suite-registry.py")
SPEC = importlib.util.spec_from_file_location("foundation_suite_registry", MODULE_PATH)
REGISTRY = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(REGISTRY)
REQUIRED_SUITES = REGISTRY.REQUIRED_SUITES
RegistryError = REGISTRY.RegistryError
evaluate = REGISTRY.evaluate


class RegistryContractTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.evidence = Path(self.temp.name)
        self.suites = [
            {"suite_id": suite_id, "status": "Pass", "evidence_artifact": f"{suite_id.lower()}.json"}
            for suite_id in REQUIRED_SUITES
        ]
        for item in self.suites:
            (self.evidence / item["evidence_artifact"]).write_text("{}\n", encoding="utf-8")

    def tearDown(self):
        self.temp.cleanup()

    def payload(self, suites=None, non_mandatory=None):
        body = {
            "gate": REGISTRY.GATE_ID,
            "mandatory_suites": self.suites if suites is None else suites,
        }
        if non_mandatory is not None:
            body["non_mandatory_suites"] = non_mandatory
        return body

    def test_all_required_suites_with_evidence_pass(self):
        result = evaluate(self.payload(), self.evidence)
        self.assertEqual(result["overall_status"], "Pass")
        self.assertEqual([x["suite_id"] for x in result["mandatory_suites"]], list(REQUIRED_SUITES))

    def test_missing_suite_is_rejected(self):
        with self.assertRaisesRegex(RegistryError, "missing mandatory suites"):
            evaluate(self.payload(self.suites[:-1]), self.evidence)

    def test_duplicate_suite_is_rejected(self):
        with self.assertRaisesRegex(RegistryError, "duplicate mandatory suite"):
            evaluate(self.payload(self.suites + [self.suites[0]]), self.evidence)

    def test_unknown_suite_is_rejected(self):
        unknown = self.suites + [{"suite_id": "FND-99", "status": "Pass", "evidence_artifact": "unknown.json"}]
        with self.assertRaisesRegex(RegistryError, "unknown mandatory suite"):
            evaluate(self.payload(unknown), self.evidence)

    def test_missing_critical_rls_suite_is_rejected(self):
        foundation_only = [item for item in self.suites if item["suite_id"].startswith("FND-")]
        with self.assertRaisesRegex(RegistryError, "missing mandatory suites"):
            evaluate(self.payload(foundation_only), self.evidence)

    def test_skipped_status_is_rejected(self):
        changed = [dict(x) for x in self.suites]
        changed[-1]["status"] = "Skipped"
        with self.assertRaisesRegex(RegistryError, "invalid status"):
            evaluate(self.payload(changed), self.evidence)

    def test_invalid_status_is_rejected(self):
        changed = [dict(x) for x in self.suites]
        changed[0]["status"] = "Skipped"
        with self.assertRaisesRegex(RegistryError, "invalid status"):
            evaluate(self.payload(changed), self.evidence)

    def test_non_string_status_is_rejected(self):
        changed = [dict(x) for x in self.suites]
        changed[0]["status"] = ["Pass"]
        with self.assertRaisesRegex(RegistryError, "invalid status"):
            evaluate(self.payload(changed), self.evidence)

    def test_pass_without_artifact_is_rejected(self):
        changed = [dict(x) for x in self.suites]
        (self.evidence / changed[0]["evidence_artifact"]).unlink()
        with self.assertRaisesRegex(RegistryError, "evidence artifact is missing"):
            evaluate(self.payload(changed), self.evidence)

    def test_symlink_artifact_is_rejected(self):
        changed = [dict(x) for x in self.suites]
        outside = self.evidence.parent / "outside-evidence.json"
        outside.write_text("{}\\n", encoding="utf-8")
        (self.evidence / changed[0]["evidence_artifact"]).unlink()
        (self.evidence / changed[0]["evidence_artifact"]).symlink_to(outside)
        with self.assertRaisesRegex(RegistryError, "evidence artifact is missing"):
            evaluate(self.payload(changed), self.evidence)

    def test_partial_or_not_run_blocks_overall(self):
        changed = [dict(x) for x in self.suites]
        changed[1]["status"] = "Not Run"
        changed[2]["status"] = "Partial"
        result = evaluate(self.payload(changed), self.evidence)
        self.assertEqual(result["overall_status"], "Blocked")

    def test_unsafe_artifact_path_is_rejected(self):
        changed = [dict(x) for x in self.suites]
        changed[0]["evidence_artifact"] = "../outside.json"
        with self.assertRaisesRegex(RegistryError, "safe evidence_artifact"):
            evaluate(self.payload(changed), self.evidence)

    def test_deferred_suite_marked_pass_is_rejected(self):
        deferred = REGISTRY.default_non_mandatory_entries()
        deferred[0]["status"] = "Pass"
        with self.assertRaisesRegex(RegistryError, "must never be Pass"):
            evaluate(self.payload(non_mandatory=deferred), self.evidence)

    def test_visible_deferred_suites_are_retained(self):
        result = evaluate(self.payload(), self.evidence)
        ids = [item["suite_id"] for item in result["non_mandatory_suites"]]
        self.assertIn("CA34-SCHEMA", ids)
        self.assertIn("OUTBOX-02", ids)
        self.assertTrue(all(item["status"] != "Pass" for item in result["non_mandatory_suites"]))
        self.assertEqual(result["gate"], REGISTRY.GATE_ID)

    def test_required_not_run_is_not_pass(self):
        changed = [dict(x) for x in self.suites]
        changed[-1]["status"] = "Not Run"
        result = evaluate(self.payload(changed), self.evidence)
        self.assertEqual(result["overall_status"], "Blocked")


if __name__ == "__main__":
    unittest.main(verbosity=2)
