"""Probe Supabase's redirect allowlist without signing in or sending email.

An intentionally invalid verification token exercises the same GetReferrer
validation as OAuth. Only redirect destinations are printed; this does not test
a completed Google sign-in or create a user session.
"""

import json
from pathlib import Path
from urllib.error import HTTPError
from urllib.parse import parse_qs, urlencode, urlsplit, urlunsplit
from urllib.request import HTTPRedirectHandler, Request, build_opener


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *_args, **_kwargs):
        return None


def main():
    root = Path(__file__).resolve().parent.parent
    config = json.loads((root / 'assets/config/public_app_config.json').read_text())
    origin = config['SHARE_BASE_URL'].rstrip('/')
    opener = build_opener(NoRedirect)
    failed = False
    for path in (None, '/', '/login', '/login?from=%2Fportfolio', '/register',
                 '/forgot-password?auth=recovery'):
        expected = origin if path is None else origin + path
        params = {'type': 'magiclink', 'token': 'invalid-migration-check'}
        if path is not None:
            params['redirect_to'] = expected
        request = Request(
            config['SUPABASE_URL'] + '/auth/v1/verify?' + urlencode(params),
            headers={'apikey': config['SUPABASE_ANON_KEY']},
        )
        try:
            response = opener.open(request, timeout=30)
        except HTTPError as error:
            response = error
        with response:
            location = urlsplit(response.headers.get('Location', ''))
            error = parse_qs(location.fragment)
            if response.code != 303 or 'error' not in error:
                raise RuntimeError(
                    f'Cannot inspect redirect allowlist (HTTP {response.code}); '
                    'check Supabase Auth URL Configuration directly.'
                )
            actual = urlunsplit(location._replace(fragment=''))
            passed = (actual.rstrip('/') == expected if path is None
                      else actual == expected)
            failed |= not passed
            label = 'Site URL' if path is None else expected
            print(f'{"PASS" if passed else "FAIL"} {label} -> {actual}')
    raise SystemExit(1 if failed else 0)


if __name__ == '__main__':
    main()
