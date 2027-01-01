"""Desktop shortcuts contain data only. Never interpret commands from a drop."""
from functools import lru_cache
from pathlib import Path
from urllib.parse import urlsplit
import os
import re
import sys

sys.path.append(str(Path(__file__).resolve().parents[1] / 'island-shelf'))


def validate(value, app):
    if app:
        if not re.fullmatch(r'[^/\x00-\x1f]{1,255}', value):
            raise ValueError('Invalid application identifier')
        return value
    url = urlsplit(value)
    if (url.scheme not in ('http', 'https') or not url.hostname or url.username is not None
            or re.search(r'[\s\x00-\x1f\x7f\\]', value) or len(value) > 8192):
        raise ValueError('Invalid web address')
    _ = url.port
    return url.hostname


def create(folder, value, name, app):
    default = validate(value, app)
    title = re.sub(r'[/\\\x00-\x1f\x7f]', ' ', name or default).strip(' .') or 'Shortcut'
    title = title.encode()[:220].decode(errors='ignore')
    extension = '.qiapp' if app else '.url'
    body = value if app else '[InternetShortcut]\nURL=' + value
    for index in range(1, 10001):
        suffix = '' if index == 1 else f' {index}'
        path = folder / (title + suffix + extension)
        try:
            with path.open('x', encoding='utf-8') as stream:
                stream.write(body + '\n')
            return str(path)
        except FileExistsError:
            continue
    raise FileExistsError(title)


def read(path):
    if path.suffix not in ('.qiapp', '.url') or not path.is_file():
        raise ValueError('Invalid shortcut')
    app = path.suffix == '.qiapp'
    with path.open(encoding='utf-8-sig') as stream:
        lines = stream.read(32769).splitlines()
    value = lines[0] if app and lines else next((s[4:] for s in lines if s.startswith('URL=')), '')
    validate(value, app)
    return {'app' if app else 'url': value}


@lru_cache(maxsize=128)
def favicon(url):
    # Only consult local browser artwork. Dropping a link makes no network request.
    try:
        import browser_favicon as icons
        cache = Path(os.environ.get('XDG_CACHE_HOME', Path.home()/'.cache'))/'quickintosh/desktop-favicons'
        for profile in icons.profiles(Path.home(), [], 'ardia chromium chrome brave firefox', '', ''):
            image = icons.lookup(profile, '', url)
            if image:
                return icons.save_png(image, cache)
    except (ImportError, OSError, ValueError):
        pass
    return ''


def scan(folder):
    result = {}
    for path in folder.iterdir():
        if path.suffix not in ('.url', '.qiapp'):
            continue
        try:
            item = read(path)
            if 'url' in item:
                url = urlsplit(item['url'])
                item = {'icon': favicon(f'{url.scheme}://{url.netloc}/')}
            result[path.name] = item
        except (OSError, ValueError):
            continue
    return result
