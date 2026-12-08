# CV import ("Import existing CV")

Imports an existing CV file into the CV wizard as a draft. Nothing is written
to the user's CV or profile until the user saves in the wizard, and the existing
manual flow (`/wizard`) is unchanged.

## User flow

1. Dashboard → **Import existing CV** (`importCv`) opens a file picker
   (PDF, DOCX, TXT; PNG/JPG are selected only to show a clear OCR message).
2. A progress dialog runs real stages: reading, extracting, identifying,
   organising, preparing. Extraction and classification run through `compute`.
   Cancel discards the result.
3. Extracted data becomes a **new CV**, without loading or comparing any saved
   CV/profile. Missing personal fields stay empty. Every extracted entry is kept,
   including similar names from different periods; no existing-profile duplicate
   filtering or scalar conflict dialog is used.
4. The extracted content is saved to the `import` draft in `cv_builder_drafts`
   and opens `/wizard/import` directly at Personal details. Review/edit in the
   normal builder stages. An unfinished import draft is replaced only after
   confirmation. The manual `new` draft is never touched. Extraction warnings
   appear as a message when the builder opens.
   While this import draft exists, the dashboard shows **Continue editing** with
   an edit icon. It reopens `/wizard/import` at the saved stage/page with its draft
   data, including after app restart. Manual `new`/saved-CV drafts do not show the
   action. Successful Generate removes the import draft and the action disappears.
   Backgrounding the import builder flushes recent edits immediately, before
   the normal autosave debounce expires.
5. The wizard's existing review and **Generate** save the CV and merge entries
   into the profile with `mergeCvIntoProfile`, which matches entries by id and
   does not overwrite other CVs' snapshots. Shared profile synchronization on
   Generate follows the same behavior as creating a manual CV.

## Section pages and display

- Each imported supplementary section has its own builder page. **Add entry**
  creates a named page; **Rename page** and **Delete page** operate on the
  current page. Deleting an optional standard page clears its draft entries and
  hides that section in the saved document; Personal information stays required.
- Project-like pages reuse the project editor and rendering, including structured
  descriptions, dates, technologies, demo/repository links and media. The optional
  `CustomEntry.project` JSON field preserves this data; older entries still load.
- The active supplementary page, renamed standard headings and removed pages
  are saved with the draft. Empty sections are omitted from review and output.
- Projects appear newest first (ongoing first, undated last), including projects
  in named groups and exported documents. Equal dates retain their input order.
- PDF extraction retains wide-gap table cells and separates mixed-size header
  runs, so side-by-side names/titles, skill columns and languages stay distinct.
  Wrapped bullets stay attached to their parent entry. Numeric dates accept both
  `MM/YYYY` and `YYYY/MM`, including ranges ending in Present.
- PDF annotation links follow their text coordinates into the owning entry.
  Only header links become personal contacts. Project source/demo/website links
  stay in the full project model for standard and named project pages. Institution
  and certificate links stay with their respective entries.
- All three project URL fields are editable and available in portfolio cards.
  Additional personal links are also visible, editable and removable in the wizard.
- Owner and visitor portfolios give each nonempty named project section its own
  bottom navigation page. Empty Projects is omitted. Named-page identity survives
  a rename, each page contains only its own projects, and navigation scrolls on
  narrow screens when the labels need more room.

## Pipeline

| Stage | Files | Responsibility |
| --- | --- | --- |
| Validation | `lib/core/import/import_source.dart` | Size ≤ 10 MB, extension, file signature (`%PDF`, `PK\x03\x04`), binary-as-text rejection, image → OCR reason. |
| Extraction | `docx_import_reader.dart`, `pdf_import_reader.dart`, `import_source.dart` (TXT) | Produces `ExtractedLine`s with heading-style and bullet hints. |
| Classification | `cv_text_parser.dart` | Header block; known and unknown headings (EN/AR); entries grouped by blank lines, bullets and date ranges; confidence per entry. |
| Mapping | `cv_import_mapper.dart` | Converts to the real models (`ExperienceEntry`, `EducationEntry`, …), duplicate keys, scalar conflicts, draft construction. |
| Dates | `import_text.dart` | Month-precise dates become ISO values. Year-only dates stay as text in the description (`Dates: 2014 - 2018`). |
| UI | `features/cv_builder/cv_import_flow.dart` | Picker, progress, replace confirmation and draft save. |

## Field mapping

| Extracted | Target |
| --- | --- |
| Name (first header line or `Name:`), title, email, phone, location, links | `ProfileDetails` (`fullName`, `professionalTitle`, `email`, `phone`, `location`, `website`, `links`) |
| Summary / Profile / الملخص | `ProfileDetails.summary` |
| Experience: `Position - Company` / `Position at Company` / `Position | Company`, dates, bullets | `ExperienceEntry` (`position`, `company`, `dateRange`, `descriptions`) |
| Education: institution and qualification (keyword-matched), dates, grade, details | `EducationEntry` |
| Skills: comma, `;`, `،`, `|` separated; `Category: items` | `SkillEntry` (`name`, `category`) |
| Languages: `Name (Level)` / `Name - Level` with explicit words only | `LanguageEntry` (`proficiency` 1–5); unknown level kept in the name |
| Certificates / Courses: name, issuer, dates, credential ID, URL, description | Categorized `CustomSection` with one editable `CustomEntry` per record; all details stay attached to their record in the builder's Additional entries step |
| Projects: title, summary, bullets, GitHub/other links | `ProjectEntry` |
| Named project groups, e.g. Mobile Projects / Research Projects | Separate categorized `CustomSection`s with original names and individual entries, dates and descriptions |
| Awards, volunteer, publications, references | Categorized `CustomSection`s with individually editable `CustomEntry` records |
| Unknown heading (e.g. `Hobbies:`) | `CustomSection` with one `CustomEntry` per entry |
| Header lines that match no field | "Imported notes" custom section (low confidence) |

The retired comparison dialog and its editing helpers have been removed. The import
button uses `buildNewCvImportDraft` with an empty owner profile and keeps all
entries. It never inherits a saved profile's name, photo, links or entries.

## Security and privacy

- The system file picker is scoped as an external activity within the current
  session. Its inactive/hidden/paused events preserve the existing unlock state;
  the result waits for resume before import continues. Success, cancellation and
  picker errors release this exception. Normal app exits still lock afterwards,
  and explicit locks, sign-out and detached/restarted activities remain protected.
- Files are held in memory only. No temporary files are written and no CV
  content is logged. Parser exceptions are replaced with a generic reason.
- DOCX: XML containing `<!DOCTYPE` or `<!ENTITY` is rejected. `word/document.xml`
  is limited to 20 MB uncompressed.
- PDF: encrypted files (`/Encrypt`) are rejected. Flate decoding is capped at
  20 MB per stream.
- Imported text is data only. It is never interpreted as instructions.
- Resource limits (checked before or during parsing; exceeding one fails with a
  localised "too complex" message and changes nothing): file size 10 MB; DOCX
  archive ≤ 2000 entries and ≤ 64 MB declared uncompressed size, XML part ≤ 20 MB;
  PDF ≤ 100 000 objects, ≤ 1000 pages, ≤ 64 MB decoded stream data in total,
  ≤ 2 000 000 content operators, Form XObject depth ≤ 8, value nesting ≤ 64,
  processing time ≤ 15 s, extracted text ≤ 2 MB (cut with a warning).
- Processing runs in a background isolate on native platforms (`compute`); on Web
  `compute` runs on the main thread, so large files can delay the browser UI.
  The progress dialog shows the real stage and can be cancelled.
- The draft uses the existing `cv_builder_drafts` table and its RLS policies.
  No schema migration is needed.

## Dependencies

- `xml: ^7.0.1` (pure Dart, DOCX XML). Already resolved through `pdf`; declared
  directly because the import imports it.
- `archive` (existing): ZIP reading for DOCX and Flate decoding for PDF
  (`ZLibDecoder`, pure Dart, so it works on web).

## Platforms

The pipeline is pure Dart with no native code, so it has the same behaviour on
Android, Web and Windows. This was verified by the Dart unit tests (VM). The
platform builds and the file picker on each platform were not run as part of
this change, and iOS, macOS and Linux folders do not exist in this project.

## Known limitations

- **OCR is not supported.** Scanned PDFs (no text layer) and PNG/JPG files show
  a localised message. This was chosen as the deferred option.
- **AI classification is not used.** Classification is deterministic and
  context-based. Output is validated against the models.
- **Arabic PDFs with shaped presentation glyphs** are now restored: presentation
  forms are mapped to NFKC base letters (generated table,
  `tools/generate_arabic_presentation_table.py`) and runs written in visual order
  are reversed at the level of units. English tokens (e-mail, URL, numbers, phone
  numbers) keep their order and brackets are un-mirrored. Verified exactly against
  the application's own PDF exports (see Tests). Two limits remain: combining
  diacritics on presentation output are approximate, and producers that place
  every glyph at its own coordinate without word runs rely on the width metrics
  of the font (`/Widths`, `/W`); fonts without metrics use an average width.
- **Plain title-case headings** without a colon are recognised only when they
  are short, followed by list content, after a blank line, and not job-title or
  company wording. Other unusual headings stay in the preceding section.
- **Year-only dates** are not normalised to a month. They are kept as text.
- **Two-column reading order** uses a vertical gutter between text columns.
  Full-width headings split the page into bands. Pages without a clear gutter are
  read top to bottom, and the builder shows a warning.
- **Editing** uses the normal CV Builder forms. Personal data, experience,
  education, projects, skills and languages use their usual stages. Supplementary
  records use Additional entries, with separate title, issuer, date range, content,
  credential and link fields. The former comparison dialog is no longer opened.
- **Generate** uses the existing `mergeCvIntoProfile` behavior for the shared
  profile. The imported document has its own snapshot and new entry ids.

## Verification and measured results

See the sections below for the evidence. Accuracy on a dataset of 20 fixtures
has not been measured: only the synthetic fixtures listed under Tests exist, and
no accuracy percentage is reported. Integration scenarios that require picking
a file through the native file picker are not automated.

## Known limitations (summary)

- OCR and AI classification are not used (deferred).
- The native file picker dialog is not automated. A widget test covers the real
  dashboard button through the real wizard using a mocked file picker platform;
  the parsers, mapping and draft isolation also have automated coverage.
- Arabic PDFs with unusual diacritic placement can differ from the source.

## Tests

`test/cv_import_test.dart` covers: validation rejections (image OCR reason,
renamed file, binary text); TXT BOM and blank-line handling; DOCX heading style,
bullet and table extraction; text PDF extraction from the `pdf` package (Flate);
the no-text PDF reason; Arabic glyph extraction from an embedded font; English
classification and mapping (header, dates, duplicates, conflicts, languages,
certificates, custom sections, draft building); Arabic headings and
Arabic-Indic month dates.

Covered by automated tests (Dart VM and widget tests, 448+ tests in the suite):

- `test/cv_import_test.dart`: validation, TXT, DOCX, PDF basics, English and
  Arabic classification and mapping, duplicates, conflicts, draft building.
- `test/arabic_recovery_test.dart`: presentation-glyph normalisation and
  visual-to-logical recovery, checked by round-tripping the application's own
  Arabic visual output (names, titles, digits, brackets, e-mail, phone).
- `test/cv_pdf_layout_test.dart`: two-column and single-column reading order,
  an embedded Arabic font, an exact-line round trip of an Arabic CV exported by
  the application's `DocumentExporter`, and the decoded-stream budget.
- `test/cv_import_parser_test.dart`: heading recognition (colon-less, Arabic,
  synonyms, job-title rejection), normalized identities and extraction warnings.
- `test/cv_import_flow_test.dart`: the dashboard button opens the real import
  wizard directly; import saves an isolated draft; picker/replacement cancellation
  and corrupted files leave storage unchanged; system back cannot dismiss the
  progress dialog; a read failure after cancellation does not show an error.
  The Continue editing test covers import-only visibility, background autosave,
  persisted edits/stage across app restart, account isolation, and removal after
  successful Generate while preserving the manual draft.
  The picker platform is mocked, while extraction and local persistence run.
  With biometric lock enabled, lifecycle tests cover selecting/cancelling a file,
  a result arriving before resume, continuing into the wizard, and locking again
  on the next ordinary app exit. `test/biometric_lock_test.dart` also checks both
  result/resume orderings, error cleanup and explicit locks.
- `test/cv_import_builder_test.dart`: new CV personal data, independently dated
  courses, per-course descriptions, bulleted/year-only records, same-title
  projects from different periods, named project groups, custom sections, DOCX
  entry headings and Arabic groups. The dashboard widget test follows every
  builder stage through Generate and verifies a new document while the previous
  CV snapshot remains unchanged.

Not covered by automated tests: the native file picker dialog,
object-stream PDFs, and a measured fixture dataset of
20 real-world CVs. These remain open.

`test/cv_import_real_pdf_test.dart` checks the supplied three-page local PDF when
present: personal fields, one experience with eight complete description bullets,
three education records, eighteen skills, two languages, four Flutter projects
and three embedded projects with their dates. It skips if the private source file
is absent. `test/entry_order_test.dart` verifies newest-first resolution and rich
custom-page JSON round trips. Builder widget tests cover creating, renaming and
deleting section pages, saving project fields and excluding empty review cards.
The fixture also verifies that project and education links never become header
contacts. `cv_pdf_layout_test.dart` includes a generated PDF with hidden hyperlink
destinations, so link ownership is checked without the private fixture.
`portfolio_project_groups_test.dart` covers owner navigation; visitor tests cover
isolated pages, rename/delete, narrow screens and all three project link actions.

Imports saved by older builds retain their previously extracted data. Re-import
the source file to reconstruct links that were previously detached from their
entries; the application does not guess ownership of an opaque URL in an old CV.
