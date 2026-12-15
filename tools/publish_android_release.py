"""Publish the requested public APK download using the existing Git login.

Credentials remain in memory; neither tokens nor credential-helper output are
written to logs. Existing published assets are never replaced by this helper.
"""

import argparse
import hashlib
import json
import subprocess
from pathlib import Path
from urllib.error import HTTPError
from urllib.request import Request, urlopen


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--publish', action='store_true')
    args = parser.parse_args()
    apk = Path('build/app/outputs/flutter-apk/app-release.apk')
    raw = apk.read_bytes()
    assert raw.startswith(b'PK'), 'Expected a built APK ZIP package'
    digest = hashlib.sha256(raw).hexdigest()
    version = next(line.split(':', 1)[1].strip() for line in Path('pubspec.yaml').read_text().splitlines() if line.startswith('version:'))
    tag = 'v' + version.split('+')[0]
    commit = subprocess.check_output(['git', 'rev-parse', 'HEAD'], text=True).strip()
    assert not subprocess.check_output(['git', 'status', '--porcelain'], text=True).strip(), 'Commit the release source before publishing'
    repo = 'MTFOODA/CVProtfolio'
    asset_name = 'cv-portfolio-builder.apk'
    credentials = subprocess.run(
        ['git', '-c', 'credential.interactive=false', 'credential', 'fill'],
        input='protocol=https\nhost=github.com\nusername=MTFOODA\n\n',
        text=True, capture_output=True, check=True,
    )
    fields = dict(line.split('=', 1) for line in credentials.stdout.splitlines() if '=' in line)
    token = fields['password']

    def api(path, data=None, method=None, binary=False):
        url = path if path.startswith('https://uploads.github.com/') else 'https://api.github.com' + path
        if binary:
            # Stream large APKs with the Windows TLS client rather than one
            # blocking Python SSL write. Pass authentication on stdin so the
            # token never appears in process arguments or temporary files.
            upload = subprocess.run(
                ['curl.exe', '--config', '-', '--http1.1', '--silent', '--show-error',
                 '--fail-with-body', '--connect-timeout', '30', '--max-time', '1800',
                 '--request', 'POST', '--header', 'Expect:',
                 '--header', 'Content-Type: application/vnd.android.package-archive',
                 '--header', 'Accept: application/vnd.github+json',
                 '--data-binary', '@' + str(apk), '--url', url],
                input='header = ' + json.dumps('Authorization: Bearer ' + token) + '\n',
                text=True, capture_output=True,
            )
            if upload.returncode:
                raise RuntimeError(f'APK upload failed: {upload.stderr.strip()}')
            return json.loads(upload.stdout)
        request = Request(url, method=method, data=data if binary or data is None else json.dumps(data).encode(), headers={
            'Authorization': 'Bearer ' + token,
            'User-Agent': 'CVPortfolio-Release/1.0',
            'Accept': 'application/vnd.github+json',
            'Content-Type': 'application/vnd.android.package-archive' if binary else 'application/json',
        })
        with urlopen(request, timeout=120) as response:
            return json.load(response)

    releases = api(f'/repos/{repo}/releases?per_page=100')
    matches = [r for r in releases if r['tag_name'] == tag]
    if matches:
        release = max(matches, key=lambda r: r['id'])
    else:
        release = api(f'/repos/{repo}/releases', {
            'tag_name': tag,
            'target_commitish': commit,
            'name': f'CV & Portfolio Builder — Android {version}',
            'draft': True,
            'prerelease': False,
            'body': (
                'Direct Android APK download for CV & Portfolio Builder.\n\n'
                f'Version: {version}\n\nSHA-256: `{digest}`\n\n'
                'Portfolio menus now support bottom navigation, a language-aware side menu, '
                'and a collapsible horizontal top menu. Up to five bottom destinations stay '
                'fixed; longer menus show a partial next item and a scrollbar. '
                'Choose the original background, geometric flat/3D shapes, or overlapping '
                'flat/3D circles. Buttons and hover states follow the selected color theme. '
                'Appearance is saved per portfolio and retained when the associated CV changes.\n\n'
                f'Build provenance: compiled from committed source `{commit}`. '
                'The project\'s existing Android signing configuration is retained.'
            ),
        }, 'POST')
    asset = next((item for item in release['assets'] if item['name'] == asset_name), None)
    if asset is not None and release['draft'] and asset['state'] == 'starter':
        # GitHub can retain an incomplete placeholder after an interrupted
        # upload. Only discard that unpublished placeholder, never a valid APK.
        request = Request(
            f'https://api.github.com/repos/{repo}/releases/assets/{asset["id"]}',
            method='DELETE', headers={
                'Authorization': 'Bearer ' + token,
                'User-Agent': 'CVPortfolio-Release/1.0',
                'Accept': 'application/vnd.github+json',
            },
        )
        with urlopen(request, timeout=120) as response:
            assert response.status == 204
        asset = None
    if asset is None:
        assert release['draft'], 'Refusing to change assets of a published release'
        upload = release['upload_url'].split('{', 1)[0] + '?name=' + asset_name
        print(f'Uploading {tag} APK ({len(raw):,} bytes)...', flush=True)
        asset = api(upload, raw, 'POST', binary=True)
    assert asset['state'] == 'uploaded' and asset['size'] == len(raw)
    assert asset.get('digest') == 'sha256:' + digest, 'Remote artifact does not match this APK'
    if args.publish and release['draft']:
        release = api(f'/repos/{repo}/releases/{release["id"]}', {'draft': False, 'make_latest': 'true'}, 'PATCH')
        asset = next(item for item in release['assets'] if item['name'] == asset_name)
    report = {
        'release_url': release['html_url'], 'tag': tag, 'draft': release['draft'],
        'download_url': asset['browser_download_url'], 'bytes': len(raw), 'sha256': digest,
    }
    Path('build/about-android-release.json').write_text(json.dumps(report, indent=2), encoding='utf-8')
    print(json.dumps(report, indent=2))


if __name__ == '__main__':
    main()
