#!/usr/bin/env python3
"""Contract tests for the CA-02 Foundation suite registry."""
import json
import tempfile
import unittest
from pathlib import Path

from foundation_suite_registry import REQUIRED_SUITES, RegistryError, evaluate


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

    def payload(self, suites=None):
        return {"mandatory_suites": self.suites if suites is None else suites}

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

    def test_invalid_status_is_rejected(self):
        changed = [dict(x) for x in self.suites]
        changed[0]["status"] = "Skipped"
        with self.assertRaisesRegex(RegistryError, "invalid status"):
            evaluate(self.payload(changed), self.evidence)

    def test_pass_without_artifact_is_rejected(self):
        changed = [dict(x) for x in self.suites]
        (self.evidence / changed[0]["evidence_artifact"]).unlink()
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


if __name__ == "__main__":
    unittest.main(verbosity=2)
