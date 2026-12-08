/// Text normalisation and date parsing shared by the classifier and mapper.
library;

const _tashkeel =
    '\u064B\u064C\u064D\u064E\u064F\u0650\u0651\u0652\u0653\u0654\u0655\u0670';

/// Lower-cases, removes Arabic diacritics and tatweel, unifies common Arabic
/// letter variants and collapses whitespace. Use it only for comparison; the
/// original text is what gets stored.
String normalizeForMatch(String value) {
  var result = value.toLowerCase();
  for (final mark in _tashkeel.split('')) {
    result = result.replaceAll(mark, '');
  }
  result = result
      .replaceAll('\u0640', '')
      .replaceAll(RegExp('[\u0623\u0625\u0622]'), '\u0627')
      .replaceAll('\u0649', '\u064A')
      .replaceAll('\u0629', '\u0647');
  return result.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Converts Arabic-Indic and Persian digits to ASCII so dates and phone
/// numbers in Arabic CVs parse the same way as Western numerals.
String normalizeDigits(String value) {
  final buffer = StringBuffer();
  for (final rune in value.runes) {
    if (rune >= 0x0660 && rune <= 0x0669) {
      buffer.writeCharCode(0x30 + rune - 0x0660);
    } else if (rune >= 0x06F0 && rune <= 0x06F9) {
      buffer.writeCharCode(0x30 + rune - 0x06F0);
    } else {
      buffer.writeCharCode(rune);
    }
  }
  return buffer.toString();
}

const Map<String, int> _monthNumbers = {
  'january': 1, 'jan': 1, 'february': 2, 'feb': 2, 'march': 3, 'mar': 3,
  'april': 4, 'apr': 4, 'may': 5, 'june': 6, 'jun': 6, 'july': 7, 'jul': 7,
  'august': 8, 'aug': 8, 'september': 9, 'sep': 9, 'sept': 9, 'october': 10,
  'oct': 10, 'november': 11, 'nov': 11, 'december': 12, 'dec': 12,
  // Arabic month names (Levant/Gregorian), normalised for matching.
  'يناير': 1, 'فبراير': 2, 'مارس': 3, 'ابريل': 4, 'مايو': 5, 'يونيو': 6,
  'يوليو': 7, 'اغسطس': 8, 'سبتمبر': 9, 'اكتوبر': 10, 'نوفمبر': 11, 'ديسمبر': 12,
};

/// A date range found in a line. Only month-precise boundaries become ISO
/// dates; a year-only boundary is left as text so nothing is invented.
class DateSpan {
  const DateSpan({
    required this.raw,
    this.startIso,
    this.endIso,
    this.isCurrent = false,
    this.isPrecise = false,
  });

  /// The matched text, kept so it can be preserved in descriptions.
  final String raw;
  final String? startIso;
  final String? endIso;
  final bool isCurrent;

  /// True when every boundary present is month-precise and can be stored
  /// as a [DateRange] without guessing.
  final bool isPrecise;
}

const _monthWord = r'[A-Za-z\u0600-\u06FF]{3,12}\.?';
const _monthYear = '(?:$_monthWord\\s*,?\\s*)?(?:19|20)\\d{2}';
const _numericMonthYear = '\\d{1,2}\\s*[/.\\-]\\s*(?:19|20)\\d{2}';
const _yearMonth = '(?:19|20)\\d{2}\\s*[/.-]\\s*\\d{1,2}';
const _presentWord =
    r'present|current|now|ongoing|today|الآن|حالي|حالياً|حاليا|حاليًا|الحاضر';
final _rangeRegex = RegExp(
  '($_yearMonth|$_numericMonthYear|$_monthYear)\\s*(?:-|\u2013|\u2014|to|until|till|\u0625\u0644\u0649|\u0627\u0644\u0649)\\s*($_yearMonth|$_numericMonthYear|$_monthYear|$_presentWord)',
  caseSensitive: false,
);
final _singleRegex = RegExp(
  '($_yearMonth|$_numericMonthYear|$_monthYear)',
  caseSensitive: false,
);
final _presentRegex = RegExp(_presentWord, caseSensitive: false);

/// Parses one side of a range. Returns the ISO value (month-precise only),
/// whether it is open-ended, and whether it was precise.
({String? iso, bool current, bool precise}) _side(String text) {
  final value = normalizeDigits(text).trim();
  final yearFirst = RegExp(r'^((?:19|20)\d{2})\s*[/.-]\s*(\d{1,2})$')
      .firstMatch(value);
  if (yearFirst != null) {
    final month = int.parse(yearFirst.group(2)!);
    return (
      iso: month >= 1 && month <= 12
          ? _iso(int.parse(yearFirst.group(1)!), month)
          : null,
      current: false,
      precise: month >= 1 && month <= 12,
    );
  }
  if (_presentRegex.hasMatch(value)) {
    return (iso: null, current: true, precise: true);
  }
  final numeric = RegExp(r'^(\d{1,2})\s*[/.\-]\s*((?:19|20)\d{2})$')
      .firstMatch(value);
  if (numeric != null) {
    final month = int.parse(numeric.group(1)!);
    if (month >= 1 && month <= 12) {
      return (
        iso: _iso(int.parse(numeric.group(2)!), month),
        current: false,
        precise: true,
      );
    }
    return (iso: null, current: false, precise: false);
  }
  final named = RegExp(r'^([^\d\s,.]+)\.?\s*,?\s*((?:19|20)\d{2})$')
      .firstMatch(value);
  if (named != null) {
    final month = _monthNumbers[normalizeForMatch(named.group(1)!)];
    if (month != null) {
      return (
        iso: _iso(int.parse(named.group(2)!), month),
        current: false,
        precise: true,
      );
    }
  }
  return (iso: null, current: false, precise: false);
}

String _iso(int year, int month) =>
    '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-01';

/// Finds the first date range in [text]. Returns null when there is none.
///
/// A single month-year date is reported as an end date (graduation, award,
/// issue date). A bare year is never normalised; callers keep it as text.
DateSpan? findDateSpan(String text) {
  final ascii = normalizeDigits(text);
  final range = _rangeRegex.firstMatch(ascii);
  if (range != null) {
    final start = _side(range.group(1)!);
    final end = _side(range.group(2)!);
    return DateSpan(
      raw: _trimNonMonthPrefix(range.group(0)!),
      startIso: start.iso,
      endIso: end.current ? null : end.iso,
      isCurrent: end.current,
      isPrecise: start.precise && end.precise && (start.iso != null),
    );
  }
  final single = _singleRegex.firstMatch(ascii);
  if (single != null) {
    final side = _side(single.group(1)!);
    if (side.iso != null) {
      return DateSpan(raw: single.group(0)!, endIso: side.iso, isPrecise: true);
    }
    return DateSpan(
      raw: _trimNonMonthPrefix(single.group(0)!),
      isPrecise: false,
    );
  }
  return null;
}

String _trimNonMonthPrefix(String value) {
  final match = RegExp(r'^([^\d\s]+)\s+((?:19|20)\d{2})').firstMatch(value);
  if (match != null &&
      !_monthNumbers.containsKey(normalizeForMatch(match.group(1)!))) {
    return value.substring(match.group(1)!.length).trimLeft();
  }
  return value;
}

/// Removes [span] from [text] and tidies the separators left behind.
String removeDateSpan(String text, DateSpan span) {
  final index = normalizeDigits(text).indexOf(span.raw);
  if (index < 0) return text.trim();
  final before = text.substring(0, index);
  final after = text.substring(index + span.raw.length);
  return '$before $after'
      .replaceAll(RegExp(r'[\(\[]\s*[\)\]]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'^[\s,|\-–—:@]+|[\s,|\-–—:@]+$'), '')
      .trim();
}
