"""Reassemble an already signed APK on GitHub after a slow local upload.

Runs only through the manual release workflow. Both the transport archive and
the final APK must match the hashes supplied by the local publisher. No signing
keys, app credentials, CV data, or model weights are transferred to the runner.
"""

import gzip
import hashlib
import json
import os
import re
from pathlib import Path
from urllib.request import Request, urlopen
from zipfile import ZipFile


def main():
    repo = os.environ['GITHUB_REPOSITORY']
    assert repo.lower() == 'mtfooda/cvprotfolio'
    tag = os.environ['RELEASE_TAG']
    digest = os.environ['APK_SHA256']
    packed_digest = os.environ['GZIP_SHA256']
    count = int(os.environ['APK_PARTS'])
    size = int(os.environ['APK_BYTES'])
    assert re.fullmatch(r'v\d+\.\d+\.\d+', tag)
    assert re.fullmatch(r'[a-f0-9]{64}', digest)
    assert re.fullmatch(r'[a-f0-9]{64}', packed_digest)
    assert 1 <= count <= 100 and 0 < size <= 300_000_000
    token = os.environ['GH_TOKEN']

    def api(path, data=None, method=None, binary=False):
        url = path if path.startswith('https://uploads.github.com/') else 'https://api.github.com' + path
        req = Request(url, method=method,
                      data=data if binary or data is None else json.dumps(data).encode(),
                      headers={'Authorization': 'Bearer ' + token,
                               'User-Agent': 'CVPortfolio-Release/1.0',
                               'Accept': 'application/vnd.github+json',
                               'Content-Type': 'application/vnd.android.package-archive' if binary else 'application/json'})
        with urlopen(req, timeout=600) as response:
            return None if response.status == 204 else json.load(response)

    releases = api(f'/repos/{repo}/releases?per_page=100')
    release = max((r for r in releases if r['tag_name'] == tag), key=lambda r: r['id'])
    assert release['draft'], 'Only unpublished draft releases can be assembled'
    assets = api(f'/repos/{repo}/releases/{release["id"]}/assets?per_page=100')
    parts = []
    packed = Path('android-release.apk.gz')
    with packed.open('wb') as dst:
        for i in range(count):
            name = f'apk-upload-{digest[:16]}-{i:04d}.gz.part'
            part = next(a for a in assets if a['name'] == name)
            assert part['state'] == 'uploaded' and 0 < part['size'] <= 4 * 1024 * 1024
            req = Request(f'https://api.github.com/repos/{repo}/releases/assets/{part["id"]}',
                          headers={'Authorization': 'Bearer ' + token,
                                   'Accept': 'application/octet-stream',
                                   'User-Agent': 'CVPortfolio-Release/1.0'})
            with urlopen(req, timeout=120) as response:
                data = response.read()
            assert len(data) == part['size']
            assert part['digest'] == 'sha256:' + hashlib.sha256(data).hexdigest()
            dst.write(data)
            parts.append(part)
    assert hashlib.sha256(packed.read_bytes()).hexdigest() == packed_digest
    apk = Path('cv-portfolio-builder.apk')
    written = 0
    with gzip.open(packed, 'rb') as src, apk.open('wb') as dst:
        while block := src.read(1024 * 1024):
            written += len(block)
            assert written <= size
            dst.write(block)
    raw = apk.read_bytes()
    assert written == size and hashlib.sha256(raw).hexdigest() == digest
    with ZipFile(apk) as archive:
        assert archive.testzip() is None
        assert 'AndroidManifest.xml' in archive.namelist()
    asset = next((a for a in assets if a['name'] == apk.name), None)
    if asset is not None and asset['state'] == 'starter':
        api(f'/repos/{repo}/releases/assets/{asset["id"]}', method='DELETE')
        asset = None
    if asset is None:
        upload = release['upload_url'].split('{', 1)[0] + '?name=' + apk.name
        asset = api(upload, raw, 'POST', binary=True)
    assert asset['state'] == 'uploaded' and asset['size'] == size
    assert asset['digest'] == 'sha256:' + digest
    for part in parts:
        api(f'/repos/{repo}/releases/assets/{part["id"]}', method='DELETE')
    api(f'/repos/{repo}/releases/{release["id"]}',
        {'draft': False, 'make_latest': 'true'}, 'PATCH')
    print(f'Published {tag}: exact signed APK, SHA-256 {digest}')


if __name__ == '__main__':
    main()
