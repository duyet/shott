import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from asc_version import pick_editable, submission_version_ids, submit_decision


def version(version_id, name, state):
    return {"id": version_id, "attributes": {"versionString": name, "appStoreState": state}}


class PickEditableTests(unittest.TestCase):
    def test_later_matching_row_wins_over_earlier_rejected(self):
        versions = [
            version("old", "0.1.1", "REJECTED"),
            version("current", "0.1.45", "PREPARE_FOR_SUBMISSION"),
        ]
        row, how = pick_editable(versions, "0.1.45")
        self.assertEqual(how, "found")
        self.assertEqual(row, versions[1])

    def test_only_prepare_row_is_renamed(self):
        row = version("draft", "0.1.42", "PREPARE_FOR_SUBMISSION")
        picked, how = pick_editable([row], "0.1.45")
        self.assertIs(picked, row)
        self.assertEqual(how, "rename")

    def test_no_editable_row_creates(self):
        self.assertEqual(pick_editable([], "0.1.45"), (None, "create"))

    def test_ready_for_sale_is_not_editable(self):
        live = version("live", "0.1.45", "READY_FOR_SALE")
        self.assertEqual(pick_editable([live], "0.1.45"), (None, "create"))


class SubmitDecisionTests(unittest.TestCase):
    def test_wrong_version_name_is_an_error(self):
        result = submit_decision("0.1.42", "0.1.45", "0.1.42", [], "id")
        self.assertIsInstance(result, str)
        self.assertNotEqual(result, "submit")
        self.assertTrue(result)

    def test_train_mismatch_is_an_error(self):
        result = submit_decision("0.1.45", "0.1.45", "0.1.42", [], "id")
        self.assertIsInstance(result, str)
        self.assertNotEqual(result, "submit")
        self.assertTrue(result)

    def test_items_for_another_version_is_an_error(self):
        result = submit_decision("0.1.45", "0.1.45", "0.1.45", ["other"], "id")
        self.assertIsInstance(result, str)
        self.assertNotEqual(result, "submit")
        self.assertTrue(result)

    def test_empty_items_submits(self):
        self.assertEqual(submit_decision("0.1.45", "0.1.45", "0.1.45", [], "id"), "submit")

    def test_already_attached_version_submits(self):
        self.assertEqual(submit_decision("0.1.45", "0.1.45", "0.1.45", ["id"], "id"), "submit")


class SubmissionVersionIdsTests(unittest.TestCase):
    def test_reads_relationship_id_and_skips_item_without_it(self):
        items = [
            {"relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": "abc"}}}},
            {"relationships": {}},
            {},
        ]
        self.assertEqual(submission_version_ids(items), ["abc"])


if __name__ == "__main__":
    unittest.main()
