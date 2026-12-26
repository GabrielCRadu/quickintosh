"""Offline contract tests for lock screen captions, using synthetic responses only."""
import hashlib
import importlib.util
import io
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
from urllib.error import HTTPError
from urllib.parse import parse_qs, urlsplit

ROOT = Path(os.getenv("QUICKINTOSH_TEST_SOURCE", Path(__file__).resolve().parents[1] / "shell/src"))
spec = importlib.util.spec_from_file_location("captions", ROOT / "assets/lockscreen/caption-source.py")
captions = importlib.util.module_from_spec(spec)
spec.loader.exec_module(captions)


class Captions(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.folder = Path(temp.name)
        self.path = self.folder / (hashlib.md5(b"A|B", usedforsecurity=False).hexdigest()[:16] + ".json")
        self.requests = []
        self.responses = []
        self.enterContext(patch("urllib.request.urlopen", self.http))

    def http(self, request, timeout):
        self.requests.append(urlsplit(request.full_url))
        self.assertTrue(self.responses, "unexpected request")
        value = self.responses.pop(0)
        if isinstance(value, Exception):
            raise value
        if isinstance(value, int):
            raise HTTPError(request.full_url, value, "fixture", {}, io.BytesIO())
        return io.BytesIO((value if isinstance(value, str) else json.dumps(value)).encode())

    def resolve(self):
        return captions.resolve("A", "B", 90, self.folder)

    def test_read_existing_entries_without_network(self):
        for value in [{}, {"synced": "[00:01]QA"}, {"plain": "B"}, {"instrumental": True}]:
            self.path.write_text(json.dumps(value))
            self.assertEqual(self.resolve(), value)
        self.assertFalse(self.requests)

    def test_bad_cache_and_duration(self):
        self.path.write_text("{")
        self.responses = [{"result": {"songs": [
            {"id": 1, "name": "C", "duration": 90000},
            {"id": 2, "name": "B", "duration": 85000},
            {"id": 3, "name": "b", "duration": 94000}]}}, {"lrc": {"lyric": "[00:01]QA\n"}}]
        self.assertEqual(self.resolve(), {"synced": "[00:01]QA"})
        self.assertEqual(parse_qs(self.requests[-1].query)["id"], ["3"])
        self.assertEqual(self.resolve(), json.loads(self.path.read_text()))

    def test_retry_throttle_and_prefer_timed_match(self):
        self.responses = [{}, {}, 429, [
            {"duration": 90, "plainLyrics": "A"},
            {"duration": 80, "syncedLyrics": "B"},
            {"duration": 89, "syncedLyrics": "[00:00]C"}]]
        with patch("time.sleep") as delay:
            self.assertEqual(self.resolve()["synced"], "[00:00]C")
            delay.assert_called_once_with(1.5)

    def test_old_plain_cache(self):
        self.responses = [{}, {}, [{"duration": 90, "plainLyrics": "other"}]]
        (self.folder / "genius_a_b.json").write_text('{"plain":"QA"}')
        self.assertEqual(self.resolve(), {"plain": "QA"})
        self.assertEqual(len(self.requests), 3)

    def test_container_boundaries(self):
        hits = [{"result": {"path": "//other.invalid"}}, {"result": {"path": "/qa"}}]
        self.responses = [{}, {}, [], [], {"response": {"sections": [{"type": "song", "hits": hits}]}},
                          '<div data-lyrics-container="true"><span>A01 &amp; B02</span><br/>C03<script>skip</script>'
                          '</div>outside<div class="Lyrics__Container"><b>D04 E05 F06</b></div>tail']
        self.assertEqual(self.resolve(), {"plain": "A01 & B02\nC03\n\nD04 E05 F06"})
        self.assertEqual(self.requests[-1].path, "/qa")

    def test_unavailable_and_empty_results(self):
        self.responses = [OSError()] * 5
        self.assertEqual(self.resolve(), {"retry": True})
        self.assertFalse(self.path.exists())
        self.responses = [{}, {}, 404, 404, {}]
        self.assertEqual(self.resolve(), {})
        self.assertEqual(self.path.read_text(), "{}")

    def test_atomic_publish_failure(self):
        self.responses = [{}, {}, [{"duration": 90, "instrumental": True}]]
        with patch("os.replace", side_effect=PermissionError):
            self.assertTrue(self.resolve()["instrumental"])
        self.assertEqual(list(self.folder.iterdir()), [])

    def test_encoding_and_short_title(self):
        self.responses = [{}, {}, [], [{"duration": 90, "syncedLyrics": "[00:00]D"}]]
        captions.resolve("QA & #", "Olá [A] - Live", 90, self.folder)
        self.assertEqual(parse_qs(self.requests[-1].query), {"artist_name": ["QA & #"], "track_name": ["Olá"]})


if __name__ == "__main__":
    unittest.main()
