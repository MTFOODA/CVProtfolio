"""Upload the signed APK in resumable compressed parts, then publish on GitHub."""

import gzip
import hashlib
import json
import subprocess
import time
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen


def main():
    assert not subprocess.check_output(['git', 'status', '--porcelain'], text=True).strip()
    repo = 'MTFOODA/CVProtfolio'
    apk = Path('build/app/outputs/flutter-apk/app-release.apk')
    raw = apk.read_bytes()
    digest = hashlib.sha256(raw).hexdigest()
    version = next(line.split(':', 1)[1].strip() for line in Path('pubspec.yaml').read_text().splitlines() if line.startswith('version:'))
    tag = 'v' + version.split('+')[0]
    packed = gzip.compress(raw, compresslevel=6, mtime=0)
    packed_digest = hashlib.sha256(packed).hexdigest()
    credentials = subprocess.run(
        ['git', '-c', 'credential.interactive=false', 'credential', 'fill'],
        input='protocol=https\nhost=github.com\nusername=MTFOODA\n\n',
        text=True, capture_output=True, check=True,
    )
    token = dict(line.split('=', 1) for line in credentials.stdout.splitlines() if '=' in line)['password']

    def api(path, data=None, method=None, binary=False):
        url = path if path.startswith('https://uploads.github.com/') else 'https://api.github.com' + path
        req = Request(url, method=method,
                      data=data if binary or data is None else json.dumps(data).encode(),
                      headers={'Authorization': 'Bearer ' + token,
                               'User-Agent': 'CVPortfolio-Release/1.0',
                               'Accept': 'application/vnd.github+json',
                               'Content-Type': 'application/octet-stream' if binary else 'application/json'})
        with urlopen(req, timeout=120) as response:
            return None if response.status == 204 else json.load(response)

    releases = api(f'/repos/{repo}/releases?per_page=100')
    matches = [r for r in releases if r['tag_name'] == tag]
    assert matches, 'Create the draft release before staging the APK'
    release = max(matches, key=lambda r: r['id'])
    assert release['draft'], 'Refusing to stage parts in a published release'
    part_size = 4 * 1024 * 1024
    count = (len(packed) + part_size - 1) // part_size
    for i in range(count):
        data = packed[i * part_size:(i + 1) * part_size]
        name = f'apk-upload-{digest[:16]}-{i:04d}.gz.part'
        expected = 'sha256:' + hashlib.sha256(data).hexdigest()
        for attempt in range(4):
            try:
                assets = api(f'/repos/{repo}/releases/{release["id"]}/assets?per_page=100')
                asset = next((a for a in assets if a['name'] == name), None)
                if asset is not None and asset['state'] == 'starter':
                    api(f'/repos/{repo}/releases/assets/{asset["id"]}', method='DELETE')
                    asset = None
                if asset is None:
                    upload = release['upload_url'].split('{', 1)[0] + '?name=' + name
                    asset = api(upload, data, 'POST', binary=True)
                assert asset['state'] == 'uploaded' and asset['size'] == len(data)
                assert asset['digest'] == expected
                print(f'Verified part {i + 1}/{count}', flush=True)
                break
            except (URLError, TimeoutError, ConnectionError, HTTPError):
                if attempt == 3:
                    raise
                time.sleep(3)
    inputs = {'tag': tag, 'apk_sha256': digest, 'gzip_sha256': packed_digest,
              'parts': str(count), 'apk_bytes': str(len(raw))}
    api(f'/repos/{repo}/actions/workflows/assemble-android-release.yml/dispatches',
        {'ref': 'main', 'inputs': inputs}, 'POST')
    Path('build/staged-android-release.json').write_text(json.dumps(inputs, indent=2))
    print(f'Dispatched verified APK assembly for {tag}', flush=True)


if __name__ == '__main__':
    main()
