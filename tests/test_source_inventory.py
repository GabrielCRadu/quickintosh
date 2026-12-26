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
