/// Shared types for the CV import pipeline.
///
/// The pipeline is: validate file -> read text lines -> classify sections and
/// entries -> map to [UserProfile] candidates. Each stage only depends on the
/// output of the previous one so each can be tested in isolation.
library;

/// Supported input formats. Images and scans are rejected with a specific
/// reason because OCR is not available on every platform.
enum ImportFormat { pdf, docx, txt }

enum ImportFailureReason {
  unsupportedFormat,
  imageOcrUnsupported,
  tooLarge,
  empty,
  corrupted,
  encrypted,
  noExtractableText,
  tooComplex,
}

/// Non-fatal extraction notes shown to the user during review. They mark
/// content whose reading order or text could not be reconstructed exactly.
enum ImportWarning {
  /// Some text uses fonts without a usable character map and was skipped.
  undecodableText,

  /// Text was read column by column because a two-column layout was detected.
  columnsReadInOrder,

  /// Arabic presentation glyphs were converted back to logical order.
  arabicGlyphsRecovered,

  /// Very large documents were cut at the extraction limit.
  textTruncated,
}

/// A user-facing import failure. [reason] is localised by the UI layer.
class ImportFailure implements Exception {
  const ImportFailure(this.reason);

  final ImportFailureReason reason;

  @override
  String toString() => 'ImportFailure(${reason.name})';
}

/// Confidence that an extracted item is correctly identified and mapped.
/// This describes extraction reliability, not the quality of the CV.
enum ImportConfidence { high, medium, low }

/// One line of text in reading order, with the structure hints the source
/// format provides.
class ExtractedLine {
  const ExtractedLine({
    required this.text,
    this.isHeadingStyle = false,
    this.isBullet = false,
    this.isBold = false,
    this.tableCells = const <String>[],
    this.links = const <String>[],
    this.linkLabels = const <String, String>{},
  });

  final String text;

  /// True when the source marks the paragraph as a heading (DOCX heading
  /// styles). PDF and TXT never set this.
  final bool isHeadingStyle;

  /// True when the line is a list item.
  final bool isBullet;

  /// The first text in the line is emphasized, useful for record boundaries.
  final bool isBold;

  /// Cell values when the line came from a table row. Empty otherwise.
  final List<String> tableCells;

  /// Hyperlinks anchored to this line, never document-wide contact links.
  final List<String> links;
  final Map<String, String> linkLabels;
}

/// Plain text extracted from a document, preserving line order. Blank lines
/// are kept as lines with empty [ExtractedLine.text] so blocks stay separated.
class ExtractedDocument {
  const ExtractedDocument({
    required this.format,
    required this.lines,
    this.warnings = const <ImportWarning>[],
  });

  final ImportFormat format;
  final List<ExtractedLine> lines;
  final List<ImportWarning> warnings;
}

/// Storage key of the draft produced by "Import existing CV". It is separate
/// from the manual new-CV draft (`new`) so neither overwrites the other.
const String importDraftKey = 'import';
