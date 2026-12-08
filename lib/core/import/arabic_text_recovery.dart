/// Recovers logical Arabic text from PDF glyph runs.
///
/// Producers that write shaped Arabic store presentation glyphs
/// (U+FB50-U+FEFF) in visual (left-to-right painting) order. This layer:
///
/// 1. Reverses the visual order of such runs at the level of *units*. A unit
///    is either one character or a whole Latin/number token (for example an
///    e-mail, URL, phone number or date part), so English text embedded in an
///    Arabic line keeps its internal order.
/// 2. Un-mirrors bracket glyphs that the visual rendering mirrored.
/// 3. Maps every presentation glyph to its NFKC base letters (contextual
///    forms, Lam-Alef ligatures and multi-letter ligatures).
///
/// Runs without presentation glyphs are assumed to be logical already and are
/// returned unchanged. Diacritics on presentation output are kept as units,
/// which is only approximate; see docs/CV_IMPORT.md.
library;

import 'arabic_presentation_table.dart';

/// Whether [code] is in Arabic Presentation Forms-A or -B.
bool isArabicPresentationForm(int code) =>
    (code >= 0xFB50 && code <= 0xFDFF) || (code >= 0xFE70 && code <= 0xFEFF);

/// Whether [text] contains any Arabic presentation glyph.
bool containsArabicPresentationForms(String text) =>
    text.runes.any(isArabicPresentationForm);

/// Whether [code] is an Arabic letter, diacritic or presentation glyph.
bool isArabicCodePoint(int code) =>
    (code >= 0x0600 && code <= 0x06FF) ||
    (code >= 0x0750 && code <= 0x077F) ||
    (code >= 0x08A0 && code <= 0x08FF) ||
    isArabicPresentationForm(code);

/// Whether [code] is a Latin letter or a Western or Arabic-Indic digit. These
/// characters keep their order inside a right-to-left run.
bool _isLtrAlphanumeric(int code) =>
    (code >= 0x30 && code <= 0x39) ||
    (code >= 0x41 && code <= 0x5A) ||
    (code >= 0x61 && code <= 0x7A) ||
    (code >= 0x0660 && code <= 0x0669) ||
    (code >= 0x06F0 && code <= 0x06F9);

/// Punctuation that joins Latin/number characters into one token
/// (`ahmed@example.com`, `+20`, `https://x.dev/a?b=1`, `15,000`).
const String _tokenJoiners = '.@-_+/:%#?=&~,';

const Map<int, int> _mirroredBrackets = {
  0x28: 0x29,
  0x29: 0x28,
  0x5B: 0x5D,
  0x5D: 0x5B,
  0x7B: 0x7D,
  0x7D: 0x7B,
  0x3C: 0x3E,
  0x3E: 0x3C,
  0xAB: 0xBB,
  0xBB: 0xAB,
};

/// Splits [run] into order-preserving units (see the library comment).
List<String> _units(String run) {
  final runes = run.runes.toList();
  final units = <String>[];
  var i = 0;
  while (i < runes.length) {
    if (_isLtrAlphanumeric(runes[i])) {
      var end = i + 1;
      while (end < runes.length) {
        final next = runes[end];
        if (_isLtrAlphanumeric(next)) {
          end++;
        } else if (_tokenJoiners.contains(String.fromCharCode(next)) &&
            end + 1 < runes.length &&
            _isLtrAlphanumeric(runes[end + 1])) {
          end += 2;
        } else {
          break;
        }
      }
      units.add(String.fromCharCodes(runes.sublist(i, end)));
      i = end;
    } else {
      units.add(String.fromCharCode(runes[i]));
      i++;
    }
  }
  return units;
}

/// Replaces each presentation glyph with its NFKC replacement. Other
/// characters are unchanged.
String normalizeArabicPresentation(String text) {
  final buffer = StringBuffer();
  for (final rune in text.runes) {
    final replacement = arabicPresentationTable[rune];
    buffer.write(replacement ?? String.fromCharCode(rune));
  }
  return buffer.toString();
}

/// Converts one PDF text run to logical order when it was written visually.
String recoverRunLogicalText(String run) {
  if (!containsArabicPresentationForms(run)) return run;
  final units = _units(run).reversed.map((unit) {
    if (unit.length == 1) {
      final code = unit.codeUnitAt(0);
      final mirror = _mirroredBrackets[code];
      if (mirror != null) return String.fromCharCode(mirror);
    }
    return unit;
  });
  return normalizeArabicPresentation(units.join());
}

/// Whether [text] is written in a right-to-left script (majority of letters).
bool isRightToLeftText(String text) {
  var arabic = 0;
  var latin = 0;
  for (final rune in text.runes) {
    if (isArabicCodePoint(rune)) {
      arabic++;
    } else if ((rune >= 0x41 && rune <= 0x5A) ||
        (rune >= 0x61 && rune <= 0x7A)) {
      latin++;
    }
  }
  return arabic > latin;
}
