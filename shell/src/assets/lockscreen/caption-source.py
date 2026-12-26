#!/usr/bin/env python3
"""Resolve the lock screen's text-only captions into one cache record."""
import hashlib
import json
import os
from pathlib import Path
import re
import sys
import tempfile


def cached(path):
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None
    if isinstance(value, dict) and (not value or value.get("instrumental") or
                                   any(isinstance(value.get(k), str) for k in ("plain", "synced"))):
        return value
    return None


def store(path, record):
    # Concurrent monitors may see this entry as soon as it exists.
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False, encoding="utf-8") as out:
        staging = Path(out.name)
        try:
            json.dump(record, out, ensure_ascii=False)
            out.close()
            os.replace(staging, path)
        finally:
            staging.unlink(missing_ok=True)


def page_text(html):
    from html.parser import HTMLParser

    class Blocks(HTMLParser):
        # Record the context at each element so nested spans cannot leak
        # adjacent navigation, recommendations or the page footer.
        def __init__(self):
            super().__init__()
            self.stack = []
            self.parts = []

        def handle_starttag(self, tag, attrs):
            mode = self.stack[-1][1] if self.stack else "outside"
            attributes = dict(attrs)
            if tag in ("script", "style", "header", "footer", "nav", "template"):
                mode = "skip"
            elif mode != "skip" and (attributes.get("data-lyrics-container") == "true" or
                                     "Lyrics__Container" in (attributes.get("class") or "")):
                mode = "inside"
            if mode == "inside" and tag in ("br", "p", "div"):
                self.parts.append("\n")
            if tag not in ("area", "base", "br", "col", "embed", "hr", "img", "input",
                           "link", "meta", "param", "source", "track", "wbr"):
                self.stack.append((tag, mode))

        def handle_endtag(self, tag):
            if tag == "br":
                return
            for pos in reversed(range(len(self.stack))):
                element, context = self.stack[pos]
                if element == tag:
                    del self.stack[pos:]
                    if context == "inside" and tag in ("p", "div"):
                        self.parts.append("\n")
                    break

        def handle_data(self, data):
            if self.stack and self.stack[-1][1] == "inside":
                self.parts.append(data)

    parser = Blocks()
    parser.feed(html)
    parser.close()
    body = "\n".join(map(str.strip, "".join(parser.parts).splitlines())).strip()
    return re.sub(r"\n{3,}", "\n\n", body)


def request(url, params=None, *, timeout=8, html=False):
    # Defer HTTP imports on the common path where captions are already local.
    from http.client import HTTPException
    from urllib.error import HTTPError
    from urllib.parse import urlencode
    from urllib.request import Request, urlopen

    if params:
        url += "?" + urlencode(params)
    agent = "quickintosh/1.0 (https://github.com/Quickintosh/quickintosh)" if url.startswith("https://lrclib.net/") else "Mozilla/5.0"
    try:
        with urlopen(Request(url, headers={"User-Agent": agent}), timeout=timeout) as response:
            body = response.read(8 * 1024 * 1024 + 1)
            if len(body) > 8 * 1024 * 1024:
                return 0, None
            return 200, body.decode("utf-8", "replace") if html else json.loads(body)
    except HTTPError as error:
        error.close()
        return error.code, None
    except (OSError, HTTPException, ValueError):
        return 0, None


def objects(value):
    if isinstance(value, list):
        yield from (item for item in value if isinstance(item, dict))


def field(obj, name):
    return obj.get(name) if isinstance(obj, dict) else None


def matches(duration, value, units=1):
    if not duration:
        return True
    try:
        return abs(float(value) / units - duration) <= 4
    except (ValueError, TypeError, OverflowError):
        return False


def normalized(text):
    return "".join(c for c in str(text or "").casefold() if c.isalnum())


def timed_text(artist, title, duration, get):
    api = "https://music.163.com/api/"
    target = normalized(title)
    for query in dict.fromkeys([f"{artist} {title}".strip(), title]):
        result = get(api + "search/get", dict(s=query, type=1, limit=10), timeout=6)
        for candidate in objects(field(field(result, "result"), "songs")):
            name = normalized(candidate.get("name"))
            if not name or not (name.startswith(target) or target.startswith(name)):
                continue
            if not matches(duration, candidate.get("duration"), 1000) or not candidate.get("id"):
                continue
            data = get(api + "song/lyric", dict(id=candidate["id"], lv=1), timeout=6)
            body = field(field(data, "lrc"), "lyric")
            if isinstance(body, str) and re.search(r"\[\d+:\d+(?:\.\d+)?\]", body):
                return {"synced": body.rstrip("\n")}
            break


def catalog(artist, title, short, duration, get):
    searches = [dict(track_name=name, artist_name=artist) for name in dict.fromkeys([title, short])]
    searches.append(dict(q=f"{artist} {short}".strip()))
    for params in searches:
        fallback = None
        for item in objects(get("https://lrclib.net/api/search", params, throttle=True)):
            if not matches(duration, item.get("duration")):
                continue
            record = {"synced": item.get("syncedLyrics"), "plain": item.get("plainLyrics"),
                      "instrumental": item.get("instrumental")}
            if isinstance(record["synced"], str) and record["synced"]:
                return record
            if not fallback and (record["instrumental"] or isinstance(record["plain"], str) and record["plain"]):
                fallback = record
        if fallback:
            return fallback


def untimed_text(artist, short, directory, get):
    # Read earlier fallback entries but write only the full track's cache key.
    slug = re.sub("[^a-z0-9]", "_", (artist + "_" + short).lower())[:32]
    old = cached(directory / f"genius_{slug}.json")
    if old and old.get("plain"):
        return old["plain"]
    host = "https://genius.com"
    query = (artist + " " + short.partition(" - ")[0]).strip()
    data = get(host + "/api/search/multi", {"q": query}, timeout=7)
    for group in objects(field(field(data, "response"), "sections")):
        if group.get("type") != "song":
            continue
        for hit in objects(group.get("hits")):
            path = field(hit.get("result"), "path")
            if not isinstance(path, str) or not re.match(r"^/[^/]", path):
                continue
            body = page_text(get(host + path, html=True) or "")
            return body if len(body) >= 20 else None


def resolve(artist, title, duration, directory):
    key = hashlib.md5(f"{artist}|{title}".encode(), usedforsecurity=False).hexdigest()[:16]
    path = directory / (key + ".json")
    hit = cached(path)
    if hit is not None:
        return hit
    answered = False

    def get(url, params=None, throttle=False, **options):
        nonlocal answered
        code, payload = request(url, params, **options)
        if throttle and code == 429:
            import time
            time.sleep(1.5)
            code, payload = request(url, params, **options)
        answered |= code in (200, 404)
        return payload

    short = re.sub(r"\s*(?:\([^)]*\)|\[[^]]*\])", "", title)
    short = re.split(r"\s+-\s+(?:.*remaster|live|radio edit)", short, flags=re.I)[0].strip() or title
    record = timed_text(artist, short, duration, get) or catalog(artist, title, short, duration, get)
    if not record or not (record.get("synced") or record.get("instrumental")):
        plain = untimed_text(artist, short, directory, get)
        if plain:
            record = {"plain": plain}
    if not record and not answered:
        return {"retry": True}
    try:
        store(path, record or {})
    except OSError:
        pass  # Read-only homes can still display a successful response.
    return record or {}


if __name__ == "__main__":
    if len(sys.argv) != 4 or not sys.argv[2].strip():
        print("{}")
    else:
        folder = Path.home() / ".cache/quickintosh/lyrics"
        seconds = int(sys.argv[3]) if sys.argv[3].isdecimal() else 0
        print(json.dumps(resolve(sys.argv[1], sys.argv[2], seconds, folder), ensure_ascii=False))
