# CV & Portfolio Builder

CV & Portfolio Builder is a Flutter app (Android, iOS, web, Windows) that builds CVs
and portfolios from one reusable profile, renders them live, and exports
PDFs matching the saved CV design plus editable DOCX files. Supabase provides auth, database,
storage and sharing. Normal startup loads the bundled public project settings;
an explicit offline mode uses local storage.

## Documentation

| Document | What it covers |
| --- | --- |
| [`PROJECT_ARCHITECTURE.md`](PROJECT_ARCHITECTURE.md) | Complete architecture: layers, data model, rendering/export, backend, limitations |
| [`GOOGLE_OAUTH_SETUP.md`](GOOGLE_OAUTH_SETUP.md) | Step-by-step Google Cloud → Supabase → Flutter sign-in setup |
| [`supabase/migrations/`](supabase/migrations) | SQL migrations that must be applied to a Supabase project |
| [`docs/SUPABASE_CONNECTION.md`](docs/SUPABASE_CONNECTION.md) | Connection audit, deployment steps and read-only verification |
| [`dart_defines.example.json`](dart_defines.example.json) | Template for build-time configuration (copy to `dart_defines.json`) |
| [`assets/branding/README.md`](assets/branding/README.md) | Logo assets, launcher-icon generation and where the display name lives |
| [`docs/VISUAL_IDENTITY.md`](docs/VISUAL_IDENTITY.md) | Blue CV monogram, spacing and accessible motion |
| [`docs/APP_FLOW_REVIEW.md`](docs/APP_FLOW_REVIEW.md) | Logic review, corrected flows, regression checks and live backend follow-up |
| [`docs/CLOUDFLARE_DEPLOYMENT.md`](docs/CLOUDFLARE_DEPLOYMENT.md) | Build, publish and verify the web app |

## Run it

```sh
flutter pub get

# Connected mode: uses assets/config/public_app_config.json automatically.
flutter run

# Explicit offline mode: local identity and local JSON storage.
flutter run --dart-define=OFFLINE_MODE=true

# Override the connection for another deployment.
cp dart_defines.example.json dart_defines.json   # PowerShell: Copy-Item
flutter run --dart-define-from-file=dart_defines.json
```

For an Android APK with real Supabase/Google authentication on Windows, run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\build_android.ps1
```

This validates the override settings and builds an ARM64 release by default.
Use `-Target android-arm`, `-Target android-x64` or `-Target universal` for other
devices. Installing a debug build again restores the development runtime and
its larger storage footprint. The Android release removes stale Flutter debug
kernel and isolate snapshots after an in-place update.
VS Code's default build task does the same. A plain `flutter build apk` also
connects using the bundled public settings. Use **CV: Offline** only for explicit
guest access. See
[`docs/ANDROID_GOOGLE_LOGIN.md`](docs/ANDROID_GOOGLE_LOGIN.md) for the Android
OAuth package and certificate checks.

`dart_defines.json` is git-ignored. Only public client values belong in it; the
Supabase service-role key and the Google OAuth client secret must never be
placed in it (or anywhere else in this repository).

## Gemini career assistant

Open **Career AI** to ask how to use the app without attaching a CV. Choose a CV
to review experience, organize skills or improve the portfolio using its saved
content. Add a job description for an evidence-based comparison.
Both Career AI and the writing assistant on every CV Builder page use Gemini
through the app's authenticated Cloudflare gateway. No model download is needed.
The API key stays on the server; the UI explains that the requested CV context
is processed by Gemini. Conversation history is saved locally per account.

Edits are previewed before applying, retain CV formatting, and support undo.
Matching percentages reflect assessed evidence, not hiring probability or a
certified ATS score. See [Gemini setup and behavior](docs/cv-ai.md).

VS Code launches both connected and offline configurations in release mode
on physical devices. Select the phone and use F5. For browser or simulator
debugging use `flutter run` from a terminal.

## iOS

The macOS workflow builds with Flutter 3.47.7, launches the app on iPhone and
iPad simulators in both appearances and checks the rendered sign-in screen.
Only then does it package the arm64 release as an unsigned IPA. Sign it before
installing on a device. The bundle ID is `com.mtfooda.cvPortfolioMaker`.
Set the public Actions variable `GOOGLE_IOS_CLIENT_ID` for native Google sign-in.
The build script registers the matching reverse URL scheme. Email login remains
available without the Google iOS client.

## Checks

```sh
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter build apk --release --target-platform=android-arm64
```

## Getting Started with Flutter

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

## CV builder, portfolio and access control

The app now ships a guided eight-step CV builder (personal information,
experience, education, projects, skills, languages, custom entries, review), a portfolio
builder that renders the same saved profile with Ocean/Forest/Rose themes, and a
portfolio settings section inside global Settings for visibility, drag-and-drop ordering,
publishing, link sharing and password protection.

Experience, education and projects accept start/end dates and an ongoing option.
Custom sections have user-defined names, structured entries, links and optional
images; they persist in drafts, the shared profile and independent CV snapshots,
and appear in previews and exports. Legacy JSON and draft step indices remain
readable. Skill search suggests bundled brand icons and technical lettermarks.
Portfolio pages appear according to visible content: About, Experience, Projects,
Skills and Certificates/Courses. Additional entries have a type picker while
retaining user-defined section names. Contact details and website/portfolio icons
live in the profile hero; see [docs/PORTFOLIO_PAGES.md](docs/PORTFOLIO_PAGES.md).
Historical settings URLs
redirect to `/settings?section=portfolio`.

Visitor links use `/p/:slug` with the web path routing strategy and SPA fallback.
They open the visitor portfolio without owner navigation; protected links resolve
only after server-side password verification. Local-only profiles cannot create
cross-device links.

Data paths that matter when you deploy:

| Capability | Where it is enforced |
| --- | --- |
| Email/password auth, Google Sign-In, password reset | Supabase Auth when configured; a device-local identity otherwise |
| Portfolio visitor password | Postgres `crypt`/`gen_salt('bf')` inside `set_portfolio_password` and `resolve_share_with_password` (`supabase/migrations/0004_portfolio_access.sql`). Local mode hashes with salted SHA-256 in `lib/data/portfolio/password_hash.dart` and is a single-device feature, not server-enforced privacy |
| Public/private visibility | `documents.published` plus the `SECURITY DEFINER` share resolvers; `resolve_share_by_slug` refuses any document that carries a password hash |
| "Downloads" dashboard statistic | Successful PDF/Word deliveries counted per account on this device in `lib/data/local/export_counter.dart`; removed after account deletion. The unowned legacy device total is discarded |
| "Portfolio views" dashboard statistic | Successful authorized share opens recorded through the existing view-counter RPC; Home sums shares of the current account's portfolio documents and refreshes when Home is selected |

Apply all migrations in `supabase/migrations/` (including
`0004_portfolio_access.sql`) before enabling password-protected portfolios in a
Supabase deployment.

Visitor images use the deployed `share-media` Edge Function; see
[the share-media deployment steps](docs/SUPABASE_SHARE_MEDIA_SETUP.md). Project
and work experience descriptions support separate items with optional headings,
shown in bold in previews, shared pages, PDF and Word. The searchable heading
picker includes broad project/work suggestions and accepts custom headings
typed directly; saved custom headings can be reused within the same description.
Existing descriptions
remain readable, and these changes need no new database migration. For the
reported Android run problem, see [the ADB diagnostic handoff](docs/ANDROID_RUN_DIAGNOSTICS.md)
and `tools/run_android_release.ps1` after connecting the phone.

Shared portfolio visitors can open the public [About page](https://cvprotfolio.mtfooda.workers.dev/about)
through the circular information icon. Developer links and official Android/web
downloads are documented in [docs/ABOUT_APP.md](docs/ABOUT_APP.md).
