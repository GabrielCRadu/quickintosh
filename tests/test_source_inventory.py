"""Check code and artwork scopes without accessing external repositories."""
from pathlib import Path
import sys
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools/reviews"))
import source_inventory


class InventoryScopes(unittest.TestCase):
    def test_regular_files_and_aliases(self):
        snapshot = {"truncated": False, "sha": "base", "tree": [
            {"type": "blob", "mode": "100644", "sha": "a", "path": "icon.png"},
            {"type": "blob", "mode": "100644", "sha": "a", "path": "copy.png"},
            {"type": "blob", "mode": "100644", "sha": "b", "path": "source.qml"},
            {"type": "blob", "mode": "120000", "sha": "c", "path": "alias.qml"},
        ]}
        listing = (b"100644 blob a\tshell/icon.png\0" b"100644 blob b\tshell/source.qml\0"
                   b"100644 blob c\tshell/name.qml\0" b"120000 blob b\tshell/link.qml\0")
        with patch.object(source_inventory.subprocess, "check_output", return_value=listing) as git:
            code = source_inventory.inventory(snapshot, "local")
            self.assertEqual(git.call_args.args[0][-1], "shell")
            self.assertEqual(code["matches"], {"shell/source.qml": ["source.qml"]})
            all_files = source_inventory.inventory(snapshot, "local", repository=True, all_files=True)
            self.assertEqual(git.call_args.args[0][-1], "--")
            self.assertEqual(all_files["count"], 2)
            self.assertEqual(all_files["matches"]["shell/icon.png"], ["icon.png", "copy.png"])

    def test_partial_tree_is_rejected(self):
        with self.assertRaises(ValueError):
            source_inventory.inventory({"truncated": True}, "local", all_files=True)


class OverlapScopes(unittest.TestCase):
    def test_report_keeps_source_line_numbers_and_excludes_links(self):
        import source_overlap as overlap
        reference = {"truncated": False, "sha": "base", "tree": [
            {"type": "blob", "sha": "a", "path": "bin/check.sh"},
            {"type": "blob", "sha": "b", "mode": "120000", "path": "alias.sh"},
        ]}
        body = "\n".join(f'echo "independent command {i}"' for i in range(5))
        listing = b"100755 blob c\ttools/check.sh\0" b"120000 blob d\ttools/link.sh\0"
        data = {"a": "#!/bin/sh\n" + body, "c": "\n\n" + body.replace(' 2"', ' 2"\n# comment')}
        with patch.object(overlap, "git", return_value=listing) as git, \
                patch.object(overlap, "read_source", side_effect=lambda oid, cache: data[oid]):
            result = overlap.rank(reference, "local", None, repository=True)
            self.assertEqual(git.call_args.args[-1], "--")
            self.assertEqual(result["sources"], 1)
            self.assertEqual(result["count"], 1)
            row = result["matches"][0]
            self.assertEqual(row["shared"], 3)
            self.assertEqual(row["longest"]["bin/check.sh"],
                             {"lines": 5, "local": [3, 8], "origin": [2, 6]})
