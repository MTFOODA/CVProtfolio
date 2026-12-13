/// Classifies extracted CV lines into a header block and sections.
///
/// Classification uses context, not keywords alone: a heading must stand on
/// its own line, entries are grouped by blank lines, bullets and date ranges,
/// and anything unrecognised is kept as a low-confidence item for review.
library;

import 'import_models.dart';
import 'import_text.dart';

enum CvSectionKind {
  summary,
  experience,
  education,
  skills,
  languages,
  certificates,
  courses,
  projects,
  awards,
  volunteer,
  publications,
  references,

  /// A heading the parser does not know. Kept as a custom section.
  custom,
}

/// A value found in the header, with the confidence of that identification.
class ParsedField {
  const ParsedField(this.value, this.confidence);
  final String value;
  final ImportConfidence confidence;
}

class ParsedHeader {
  const ParsedHeader({
    this.fullName,
    this.professionalTitle,
    this.email,
    this.phone,
    this.location,
    this.website,
    this.links = const <ParsedField>[],
    this.linkLabels = const <String, String>{},
    this.militaryStatus,
    this.additionalPhones = const [],
    this.unmatchedLines = const <String>[],
  });

  final ParsedField? fullName;
  final ParsedField? professionalTitle;
  final ParsedField? email;
  final ParsedField? phone;
  final ParsedField? location;
  final ParsedField? website;
  final List<ParsedField> links;
  final Map<String, String> linkLabels;
  final ParsedField? militaryStatus;
  final List<String> additionalPhones;

  /// Header lines that did not match any field. Preserved for review.
  final List<String> unmatchedLines;
}

/// One entry inside a section, before it is mapped to a profile model.
class ParsedEntry {
  const ParsedEntry({
    required this.headerLines,
    required this.bullets,
    required this.bodyLines,
    this.dates,
    this.location,
    this.links = const [],
    this.groupTitle,
    required this.confidence,
  });

  final List<String> headerLines;
  final List<String> bullets;
  final List<String> bodyLines;
  final DateSpan? dates;
  final String? location;
  final List<String> links;
  final String? groupTitle;
  final ImportConfidence confidence;

  String get firstLine => headerLines.isEmpty ? '' : headerLines.first;
}

class ParsedSection {
  const ParsedSection({
    required this.kind,
    required this.title,
    this.entries = const <ParsedEntry>[],
    this.summaryLines = const <String>[],
    this.confidence = ImportConfidence.medium,
  });

  final CvSectionKind kind;

  /// The heading as written in the document.
  final String title;
  final List<ParsedEntry> entries;
  final List<String> summaryLines;
  final ImportConfidence confidence;
}

class ParsedCv {
  const ParsedCv({
    required this.header,
    required this.sections,
    this.warnings = const <ImportWarning>[],
    this.sourceText = '',
  });

  final ParsedHeader header;
  final List<ParsedSection> sections;

  /// Extraction warnings carried from the document, shown during review.
  final List<ImportWarning> warnings;

  /// The extracted text in reading order, for "view original text".
  final String sourceText;
}

const Map<CvSectionKind, List<String>> _headings = {
  CvSectionKind.summary: [
    'summary',
    'professional summary',
    'profile',
    'about me',
    'about',
    'objective',
    'career objective',
    'personal statement',
    'executive summary',
    'الملخص',
    'الملخص المهني',
    'نبذة',
    'نبذة مختصرة',
    'الهدف المهني',
    'الهدف',
    'ملف شخصي',
    'الملف الشخصي',
    'لمحة عامة',
  ],
  CvSectionKind.experience: [
    'experience',
    'work experience',
    'professional experience',
    'employment',
    'employment history',
    'work history',
    'career history',
    'الخبرات',
    'الخبرة',
    'الخبرة المهنية',
    'الخبرات المهنية',
    'الخبرات العملية',
    'سجل العمل',
    'التجارب المهنية',
    'تجربة العمل',
    'الخبرة العملية',
  ],
  CvSectionKind.education: [
    'education',
    'academic background',
    'qualifications',
    'education and training',
    'academic qualifications',
    'التعليم',
    'المؤهلات',
    'المؤهلات العلمية',
    'المؤهلات الأكاديمية',
    'الخلفية الأكاديمية',
    'الدراسة',
  ],
  CvSectionKind.skills: [
    'skills',
    'soft skills',
    'personal skills',
    'technical skills',
    'core skills',
    'key skills',
    'competencies',
    'المهارات',
    'المهارات التقنية',
    'المهارات الأساسية',
    'الكفاءات',
    'مهارات',
  ],
  CvSectionKind.languages: [
    'language',
    'languages',
    'language skills',
    'اللغات',
    'اللغات الأجنبية',
    'مهارات اللغة',
  ],
  CvSectionKind.certificates: [
    'certificates',
    'certifications',
    'licenses',
    'licences',
    'professional certifications',
    'الشهادات',
    'الشهادات المهنية',
    'التراخيص',
    'الشهادات المعتمدة',
  ],
  CvSectionKind.courses: [
    'courses',
    'training',
    'trainings',
    'training courses',
    'courses and training',
    'الدورات',
    'الدورات التدريبية',
    'التدريب',
    'الدورات والتدريب',
  ],
  CvSectionKind.projects: [
    'projects',
    'personal projects',
    'key projects',
    'projects and portfolio',
    'المشاريع',
    'مشاريع',
    'المشروعات',
    'مشاريع شخصية',
  ],
  CvSectionKind.awards: [
    'awards',
    'honors',
    'honours',
    'achievements',
    'awards and honors',
    'الجوائز',
    'الإنجازات',
    'الانجازات',
    'التكريمات',
    'الجوائز والتكريمات',
  ],
  CvSectionKind.volunteer: [
    'volunteer',
    'volunteering',
    'volunteer experience',
    'volunteer work',
    'التطوع',
    'العمل التطوعي',
    'الأنشطة التطوعية',
    'خبرة تطوعية',
  ],
  CvSectionKind.publications: [
    'publications',
    'articles',
    'research',
    'research papers',
    'المنشورات',
    'الأبحاث',
    'المقالات',
    'المنشورات العلمية',
  ],
  CvSectionKind.references: [
    'references',
    'professional references',
    'المراجع',
    'المرجعيات',
    'المراجع المهنية',
  ],
};

final Map<String, CvSectionKind> _headingIndex = {
  for (final entry in _headings.entries)
    for (final heading in entry.value) normalizeForMatch(heading): entry.key,
};

CvSectionKind? _knownHeading(String text) {
  final key = normalizeForMatch(text).replaceAll(RegExp(r'[:：]+$'), '').trim();
  return _headingIndex[key] ??
      _extendedHeadingIndex[key] ??
      _specializedHeading(text);
}

/// Preserve named groups such as "Mobile Projects" and "Online Courses".
/// Singular titles ("Python Course") are entries, not section headings.
CvSectionKind? _specializedHeading(String text) {
  final key = normalizeForMatch(text).replaceAll(RegExp(r'[:：]+$'), '').trim();
  if (key.length > 65 ||
      RegExp(r'[\d@|/]').hasMatch(key) ||
      key.split(' ').length > 6) {
    return null;
  }
  if (RegExp(r'\bprojects\b|مشاريع|مشروعات').hasMatch(key)) {
    return CvSectionKind.projects;
  }
  if (RegExp(r'\bcourses\b|دورات|كورسات').hasMatch(key)) {
    return CvSectionKind.courses;
  }
  if (RegExp(r'\b(certificates|certifications)\b|شهادات').hasMatch(key)) {
    return CvSectionKind.certificates;
  }
  return null;
}

bool isSpecializedCvHeading(String text) {
  final key = normalizeForMatch(text).replaceAll(RegExp(r'[:：]+$'), '').trim();
  return !_headingIndex.containsKey(key) &&
      !_extendedHeadingIndex.containsKey(key) &&
      _specializedHeading(text) != null;
}

final _emailRegex = RegExp(r'[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}');
final _urlRegex = RegExp(
  r'((?:https?://|www\.)[^\s|,]+|(?:linkedin\.com|github\.com|gitlab\.com)/[^\s|,]+)',
  caseSensitive: false,
);
final _bulletRegex = RegExp(r'^[•·▪‣◦●\-–*]\s+');
final _labelRegex = RegExp(
  r'^([A-Za-z\u0600-\u06FF][A-Za-z\u0600-\u06FF ]{1,24})\s*[:：]\s*(.+)$',
);

const Map<String, String> _labelKeys = {
  'name': 'name',
  'full name': 'name',
  'الاسم': 'name',
  'الاسم الكامل': 'name',
  'email': 'email',
  'e-mail': 'email',
  'mail': 'email',
  'البريد': 'email',
  'البريد الالكتروني': 'email',
  'البريد الإلكتروني': 'email',
  'phone': 'phone',
  'mobile': 'phone',
  'tel': 'phone',
  'telephone': 'phone',
  'الهاتف': 'phone',
  'الجوال': 'phone',
  'موبايل': 'phone',
  'رقم الهاتف': 'phone',
  'location': 'location',
  'address': 'location',
  'city': 'location',
  'العنوان': 'location',
  'الموقع': 'location',
  'المكان': 'location',
  'title': 'title',
  'position': 'title',
  'job title': 'title',
  'المسمى الوظيفي': 'title',
  'الوظيفة': 'title',
  'website': 'website',
  'portfolio': 'website',
  'web': 'website',
  'الموقع الإلكتروني': 'website',
};

/// Additional heading synonyms, keyed by normalised text.
final Map<String, CvSectionKind> _extendedHeadingIndex = {
  for (final entry in const <String, CvSectionKind>{
    'core competencies': CvSectionKind.skills,
    'key skills and competencies': CvSectionKind.skills,
    'professional skills': CvSectionKind.skills,
    'المهارات الفنية': CvSectionKind.skills,
    'professional development': CvSectionKind.courses,
    'continuing education': CvSectionKind.courses,
    'التطوير المهني': CvSectionKind.courses,
    'selected projects': CvSectionKind.projects,
    'key projects': CvSectionKind.projects,
    'المشاريع المختارة': CvSectionKind.projects,
    'key achievements': CvSectionKind.awards,
    'honors and awards': CvSectionKind.awards,
    'honours and awards': CvSectionKind.awards,
    'الإنجازات الرئيسية': CvSectionKind.awards,
    'work history': CvSectionKind.experience,
    'السيرة المهنية': CvSectionKind.experience,
    'الخبرات العملية': CvSectionKind.experience,
    'academic qualifications': CvSectionKind.education,
    'المؤهلات الأكاديمية': CvSectionKind.education,
    'professional references': CvSectionKind.references,
  }.entries)
    normalizeForMatch(entry.key): entry.value,
};

/// Headings that are recognised but have no dedicated model. They are kept as
/// custom sections, with medium confidence because the heading itself is known.
final Set<String> _knownCustomHeadings = {
  for (final heading in const [
    'hobbies',
    'hobbies and interests',
    'interests and hobbies',
    'interests',
    'hobby',
    'activities',
    'extracurricular activities',
    'memberships',
    'professional memberships',
    'publications and talks',
    'الهوايات',
    'الهوايات والاهتمامات',
    'هوايات',
    'الاهتمامات',
    'اهتمامات',
    'الأنشطة',
    'الانشطة',
    'العضويات',
  ])
    normalizeForMatch(heading),
};

bool _isKnownCustomHeading(String text) {
  final key = normalizeForMatch(text).replaceAll(RegExp(r'[:：]+$'), '').trim();
  return _knownCustomHeadings.contains(key);
}

/// Words that mark a line as a job title or company rather than a heading.
final RegExp _roleOrCompanyWords = RegExp(
  r'\b(developer|engineer|manager|analyst|designer|consultant|specialist|lead|intern|officer|assistant|director|architect|coordinator|supervisor|inc|llc|ltd|corp|corporation|company|co)\b|مطور|مهندس|مدير|محلل|مصمم|أخصائي|مساعد|شركة',
  caseSensitive: false,
);

/// A short standalone line after a blank line, followed by list-like content,
/// with no date and no role or company wording, is a heading even without a
/// colon or a dictionary match ("Hobbies" then "Chess, photography").
bool _isContextualHeading(List<ExtractedLine> lines, int index) {
  if (index == 0) return false;
  if (lines[index - 1].text.trim().isNotEmpty) return false;
  final text = lines[index].text.trim();
  if (text.length > 40 || RegExp(r'[\d@:,;|/()\[\]]').hasMatch(text)) {
    return false;
  }
  final words = text.split(RegExp(r'\s+'));
  if (words.length > 4 || text.endsWith('.') || text.endsWith('?')) {
    return false;
  }
  if (!RegExp(r'^[A-Z\u0600-\u06FF]').hasMatch(text)) return false;
  if (_roleOrCompanyWords.hasMatch(text) || _labelRegex.hasMatch(text)) {
    return false;
  }
  var next = index + 1;
  while (next < lines.length && lines[next].text.trim().isEmpty) {
    next++;
  }
  if (next >= lines.length) return false;
  final following = lines[next];
  if (following.isBullet) return true;
  final nextText = following.text.trim();
  if (findDateSpan(nextText) != null) return false;
  if (_roleOrCompanyWords.hasMatch(nextText) && !nextText.contains(',')) {
    return false;
  }
  if (next + 1 < lines.length && findDateSpan(lines[next + 1].text) != null) {
    return true;
  }
  return nextText.contains(',') ||
      nextText.contains(';') ||
      nextText.split(RegExp(r'\s+')).length >= 6;
}

ParsedCv parseCvText(ExtractedDocument document) {
  final headerLines = <String>[];
  final headerLinks = <String>[];
  final headerLinkLabels = <String, String>{};
  final raw = <_RawSection>[];
  _RawSection? current;
  var sawKnownHeading = false;
  final lines = document.lines;

  for (var index = 0; index < lines.length; index++) {
    final line = lines[index];
    final text = line.text.trim();
    if (text.isEmpty) {
      current?.lines.add(line);
      continue;
    }
    final isBullet = line.isBullet || _bulletRegex.hasMatch(text);
    final known = isBullet ? null : _knownHeading(text);
    final knownCustom =
        !isBullet && known == null && _isKnownCustomHeading(text);
    final entryDetailHeading =
        current?.kind == CvSectionKind.skills &&
            known == null &&
            !knownCustom ||
        current != null &&
            {
              CvSectionKind.projects,
              CvSectionKind.experience,
              CvSectionKind.education,
            }.contains(current.kind) &&
            current.lines.any((line) => line.text.trim().isNotEmpty) &&
            RegExp(
              r'^(?:(?:key|core|main)\s+)?(?:features(?:\s+include)?|responsibilities|technologies(?:\s*(?:&|and)\s*tools)?|tools|highlights)\s*:$',
              caseSensitive: false,
            ).hasMatch(text);
    final headingLike =
        !entryDetailHeading &&
        !isBullet &&
        (known != null ||
            knownCustom ||
            (sawKnownHeading &&
                !_looksLikeEntryHeading(lines, index, current) &&
                (line.isHeadingStyle ||
                    _isShortCapsHeading(text) ||
                    _isColonHeading(text))) ||
            (!_looksLikeEntryHeading(lines, index, current) &&
                _isContextualHeading(lines, index)));
    if (headingLike) {
      sawKnownHeading = sawKnownHeading || known != null;
      current = _RawSection(
        kind: known ?? CvSectionKind.custom,
        title: text.replaceAll(RegExp(r'[:：]+$'), '').trim(),
        known: known != null || knownCustom,
      );
      raw.add(current);
      continue;
    }
    if (current == null) {
      headerLines.addAll(line.tableCells.isNotEmpty ? line.tableCells : [text]);
      headerLinks.addAll(line.links);
      headerLinkLabels.addAll(line.linkLabels);
    } else {
      current.lines.add(line);
    }
  }

  final header = _parseHeader(headerLines, headerLinks, headerLinkLabels);
  final sections = <ParsedSection>[];
  for (final section in raw) {
    sections.add(_buildSection(section));
  }
  return ParsedCv(
    header: header,
    sections: sections,
    warnings: document.warnings,
    sourceText: document.lines.map((line) => line.text).join('\n'),
  );
}

class _RawSection {
  _RawSection({required this.kind, required this.title, required this.known});

  final CvSectionKind kind;
  final String title;
  final bool known;
  final List<ExtractedLine> lines = [];
}

bool _looksLikeEntryHeading(
  List<ExtractedLine> lines,
  int index,
  _RawSection? current,
) {
  if (current == null ||
      current.kind == CvSectionKind.summary ||
      current.kind == CvSectionKind.skills ||
      current.kind == CvSectionKind.languages) {
    return false;
  }
  if (findDateSpan(lines[index].text) != null) return true;
  var next = index + 1;
  while (next < lines.length && lines[next].text.trim().isEmpty) {
    next++;
  }
  return next < lines.length && findDateSpan(lines[next].text) != null;
}

bool _isShortCapsHeading(String text) {
  if (text.length > 40 || RegExp(r'\d|@').hasMatch(text)) return false;
  final words = text.split(RegExp(r'\s+'));
  if (words.length > 4) return false;
  final letters = text.replaceAll(RegExp(r'[^A-Za-z]'), '');
  return letters.length >= 3 && letters == letters.toUpperCase();
}

/// A short title ending in a colon, such as "Hobbies:". Plain title-case
/// headings without a colon are not detected and stay in the preceding
/// section, which the review step shows.
bool _isColonHeading(String text) {
  if (!text.endsWith(':') && !text.endsWith('\uFF1A')) return false;
  if (RegExp(r'\d|@').hasMatch(text)) return false;
  return text.split(RegExp(r'\s+')).length <= 4;
}

ParsedHeader _parseHeader(
  List<String> lines,
  List<String> documentLinks,
  Map<String, String> linkLabels,
) {
  ParsedField? name;
  ParsedField? title;
  ParsedField? email;
  ParsedField? phone;
  ParsedField? location;
  ParsedField? website;
  ParsedField? militaryStatus;
  final additionalPhones = <String>[];
  final links = <ParsedField>[];
  final unmatched = <String>[];
  var positional = 0;

  void addLink(String url, ImportConfidence confidence) {
    final cleaned = url.replaceAll(RegExp(r'[.;)]+$'), '');
    if (links.every((l) => l.value != cleaned)) {
      links.add(ParsedField(cleaned, confidence));
    }
  }

  String contactLabelKey(String value) =>
      normalizeForMatch(value)
          .replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');
  final contactLabels = linkLabels.values
      .map(contactLabelKey)
      .where((s) => s.isNotEmpty)
      .toSet();
  for (final raw in lines) {
    final line = raw
        .split('|')
        .where((part) => !contactLabels.contains(contactLabelKey(part)))
        .join(' | ')
        .trim();
    if (line.isEmpty) continue;
    final military = RegExp(
      r'^(?:(?:military(?: service)?(?: status)?)\s*:\s*)?(exempt(?:ed)?|completed|deferred|not served)$',
      caseSensitive: false,
    ).firstMatch(line);
    if (military != null) {
      militaryStatus = ParsedField(military.group(1)!, ImportConfidence.high);
      continue;
    }
    final label = _labelRegex.firstMatch(line);
    final labelKey = label == null
        ? null
        : _labelKeys[normalizeForMatch(label.group(1)!)];
    if (label != null && labelKey != null) {
      final value = label.group(2)!.trim();
      switch (labelKey) {
        case 'name':
          name ??= ParsedField(value, ImportConfidence.high);
        case 'email':
          email ??= ParsedField(value, ImportConfidence.high);
        case 'phone':
          phone ??= ParsedField(value, ImportConfidence.high);
        case 'location':
          location ??= ParsedField(value, ImportConfidence.high);
        case 'title':
          title ??= ParsedField(value, ImportConfidence.high);
        case 'website':
          website ??= ParsedField(value, ImportConfidence.high);
      }
      continue;
    }
    final emailMatch = _emailRegex.firstMatch(line);
    if (emailMatch != null) {
      email ??= ParsedField(emailMatch.group(0)!, ImportConfidence.high);
    }
    final urls = _urlRegex.allMatches(line).map((m) => m.group(0)!).toList();
    for (final url in urls) {
      addLink(url, ImportConfidence.high);
    }
    // Contact lines often hold several values ("email | phone"), so only the
    // unconsumed remainder is checked for phone and name/title/location.
    var remainder = line;
    if (emailMatch != null) {
      remainder = remainder.replaceAll(emailMatch.group(0)!, ' ');
    }
    for (final url in urls) {
      remainder = remainder.replaceAll(url, ' ');
    }
    remainder = remainder
        .replaceAll(RegExp(r'^[\s|,;·•/]+|[\s|,;·•/]+$'), '')
        .trim();
    if (remainder.isEmpty) continue;
    final phoneParts = remainder
        .split(RegExp(r'[,;/]'))
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList();
    if (phoneParts.isNotEmpty &&
        phoneParts.every(
          (part) =>
              normalizeDigits(part).replaceAll(RegExp(r'\D'), '').length >= 7 &&
              RegExp(r'^[+\d\s()\-.]+$').hasMatch(normalizeDigits(part)),
        )) {
      for (final part in phoneParts) {
        if (phone == null) {
          phone = ParsedField(part, ImportConfidence.high);
        } else if (phone.value != part && !additionalPhones.contains(part)) {
          additionalPhones.add(part);
        }
      }
      continue;
    }
    positional++;
    if (name == null && positional == 1 && _looksLikeName(remainder)) {
      name = ParsedField(remainder, ImportConfidence.medium);
    } else if (location == null && _looksLikeLocation(remainder)) {
      location = ParsedField(remainder, ImportConfidence.medium);
    } else if (title == null &&
        name != null &&
        _looksLikeShortTitle(remainder)) {
      title = ParsedField(remainder, ImportConfidence.medium);
    } else if (location == null && _looksLikeLocation(remainder)) {
      location = ParsedField(remainder, ImportConfidence.medium);
    } else {
      unmatched.add(remainder);
    }
  }

  for (final link in documentLinks) {
    if (link.startsWith('mailto:')) {
      final address = Uri.tryParse(link)?.path;
      if (address != null && _emailRegex.hasMatch(address)) {
        email ??= ParsedField(address, ImportConfidence.high);
      }
      continue;
    }
    if (link.startsWith('tel:')) {
      final number = Uri.tryParse(link)?.path;
      if (number != null && number.isNotEmpty) {
        phone ??= ParsedField(number, ImportConfidence.high);
      }
      continue;
    }
    if (!links.any(
      (item) =>
          item.value.replaceFirst(RegExp(r'^https?://'), '') ==
          link.replaceFirst(RegExp(r'^https?://'), ''),
    )) {
      addLink(link, ImportConfidence.high);
    }
    if (!RegExp(r'linkedin\.com|github\.com|gitlab\.com').hasMatch(link)) {
      website ??= ParsedField(link, ImportConfidence.high);
    }
  }
  if (website != null) {
    unmatched.removeWhere((line) => normalizeForMatch(line) == 'portfolio');
  }
  return ParsedHeader(
    fullName: name,
    professionalTitle: title,
    email: email,
    phone: phone,
    location: location,
    website: website,
    links: links,
    linkLabels: linkLabels,
    militaryStatus: militaryStatus,
    additionalPhones: additionalPhones,
    unmatchedLines: unmatched,
  );
}

bool _looksLikeName(String line) {
  if (line.length > 60 || RegExp(r'[\d@/:|]').hasMatch(line)) return false;
  final words = line.split(RegExp(r'\s+'));
  return words.length >= 2 && words.length <= 5;
}

bool _looksLikeShortTitle(String line) {
  if (line.length > 80 || RegExp(r'[@:|/]').hasMatch(line)) return false;
  return line.split(RegExp(r'\s+')).length <= 8;
}

bool _looksLikeLocation(String line) =>
    line.contains(',') &&
    !line.contains(':') &&
    !line.endsWith('.') &&
    !RegExp(r'\d').hasMatch(line) &&
    line.split(RegExp(r'\s+')).length <= 6;

ParsedSection _buildSection(_RawSection raw) {
  if (raw.kind == CvSectionKind.summary) {
    final lines = <String>[];
    var paragraph = <String>[];
    void flush() {
      if (paragraph.isNotEmpty) lines.add(paragraph.join(' '));
      paragraph = [];
    }

    for (final line in raw.lines) {
      final text = line.text.trim().replaceFirst(_bulletRegex, '');
      if (text.isEmpty) {
        if (paragraph.isNotEmpty &&
            RegExp(r'[.!?؟]["”\x27)]?$').hasMatch(paragraph.last)) {
          flush();
        }
      } else {
        paragraph.add(text);
      }
    }
    flush();
    return ParsedSection(
      kind: CvSectionKind.summary,
      title: raw.title,
      summaryLines: lines,
      confidence: ImportConfidence.high,
    );
  }
  final entries = raw.kind == CvSectionKind.skills
      ? _groupSkills(raw.lines, raw.title)
      : _groupEntries(
          _expandTableEntries(raw.lines, raw.kind),
          known: raw.known,
          kind: raw.kind,
        );
  return ParsedSection(
    kind: raw.kind,
    title: raw.title,
    entries: entries,
    confidence: raw.known ? ImportConfidence.medium : ImportConfidence.low,
  );
}

List<ParsedEntry> _groupSkills(List<ExtractedLine> lines, String sectionTitle) {
  final entries = <ParsedEntry>[];
  var group =
      {
        'skills',
        'technical skills',
        'core skills',
      }.contains(normalizeForMatch(sectionTitle))
      ? null
      : sectionTitle;
  _EntryBuilder? current;
  void close() {
    if (current != null && current!.hasContent) {
      entries.add(current!.build(known: true));
    }
    current = null;
  }

  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    final text = line.text.trim().replaceFirst(_bulletRegex, '');
    if (text.isEmpty) continue;
    final inline = RegExp(r'^(.{2,50}?)\s+[–—-]\s+(.+)$').firstMatch(text);
    final next = lines
        .skip(i + 1)
        .where((l) => l.text.trim().isNotEmpty)
        .firstOrNull;
    final heading =
        !line.isBullet &&
        inline == null &&
        !text.contains('\t') &&
        (line.isBold || line.isHeadingStyle) &&
        next?.isBullet == true &&
        !text.endsWith('.');
    if (heading) {
      close();
      group = text;
      continue;
    }
    if (!line.isBullet &&
        !line.isBold &&
        inline == null &&
        current?.listEntry == true) {
      current!.headerLines[current!.headerLines.length - 1] += ' $text';
      continue;
    }
    close();
    current = _EntryBuilder()
      ..groupTitle = inline?.group(1)?.trim() ?? group
      ..headerLines.add(inline?.group(2)?.trim() ?? text)
      ..listEntry = line.isBullet;
  }
  close();
  return entries;
}

List<ExtractedLine> _expandTableEntries(
  List<ExtractedLine> lines,
  CvSectionKind kind,
) {
  if (kind != CvSectionKind.certificates) return lines;
  return [
    for (final line in lines)
      if (line.tableCells.length >= 2 && findDateSpan(line.text) == null)
        for (final cell in line.tableCells.where(
          (cell) => cell.trim().isNotEmpty,
        ))
          ExtractedLine(
            text: cell,
            isHeadingStyle: true,
            links: [
              for (final url in line.links)
                if (line.linkLabels[url] case final label?)
                  if (normalizeForMatch(cell)
                      .replaceAll(' ', '')
                      .contains(normalizeForMatch(label).replaceAll(' ', '')))
                    url,
            ],
          )
      else
        line,
  ];
}

/// Groups lines into entries. A new entry starts after a blank line, after a
/// bulleted block when a non-bullet line follows, or when a second date range
/// appears. A non-bullet line is a header line for the first two positions.
List<ParsedEntry> _groupEntries(
  List<ExtractedLine> lines, {
  required bool known,
  required CvSectionKind kind,
}) {
  final entries = <ParsedEntry>[];
  _EntryBuilder? open;

  void close() {
    final builder = open;
    if (builder != null && builder.hasContent) {
      entries.add(builder.build(known: known));
    }
    open = null;
  }

  final listEntries = {
    CvSectionKind.courses,
    CvSectionKind.certificates,
    CvSectionKind.awards,
    CvSectionKind.references,
  }.contains(kind);
  for (var index = 0; index < lines.length; index++) {
    final line = lines[index];
    final text = line.text.trim();
    if (text.isEmpty) {
      var next = index + 1;
      while (next < lines.length && lines[next].text.trim().isEmpty) {
        next++;
      }
      if (open != null &&
          next < lines.length &&
          ((open!.dates == null && findDateSpan(lines[next].text) != null) ||
              (open!.headerLines.isNotEmpty &&
                  (lines[next].isBullet ||
                      _bulletRegex.hasMatch(lines[next].text))))) {
        continue;
      }
      close();
      continue;
    }
    final isBullet = line.isBullet || _bulletRegex.hasMatch(text);
    var clean =
        (kind == CvSectionKind.skills || kind == CvSectionKind.languages)
        ? text.replaceFirst(_bulletRegex, '')
        : text.replaceFirst(_bulletRegex, '').replaceAll('\t', ' ');
    final dates = findDateSpan(clean);
    if (isBullet) {
      if (kind == CvSectionKind.education &&
          (open == null ||
              RegExp(
                r'^(?:bachelor|master|b\.?sc|m\.?sc|ph\.?d|diploma|degree)',
                caseSensitive: false,
              ).hasMatch(clean))) {
        close();
        open = _EntryBuilder()
          ..headerLines.add(clean)
          ..links.addAll(line.links)
          ..dates = dates;
        continue;
      }
      if (kind == CvSectionKind.education &&
          RegExp(
            r'^(?:grade|gpa|cgpa)\s*:',
            caseSensitive: false,
          ).hasMatch(clean)) {
        open ??= _EntryBuilder();
        open!.bodyLines.add(clean);
        continue;
      }
      // A list of courses/certifications contains one record per bullet.
      // Bullets under an existing title remain that record's description.
      if (listEntries &&
          (open == null ||
              open!.headerLines.isEmpty ||
              (dates != null && open!.dates != null))) {
        close();
        open = _EntryBuilder()
          ..headerLines.add(clean)
          ..links.addAll(line.links)
          ..dates = dates;
        // Consecutive list entries have no separate heading; mark their origin.
        open!.listEntry = true;
        continue;
      }
      if (listEntries && open?.listEntry == true) {
        close();
        open = _EntryBuilder()
          ..headerLines.add(clean)
          ..links.addAll(line.links)
          ..dates = dates
          ..listEntry = true;
        continue;
      }
      open ??= _EntryBuilder();
      open!.bullets.add(clean);
      open!.links.addAll(line.links);
      continue;
    }
    final builder = open;
    final styledRecord =
        line.isBold &&
        !RegExp(
          r'^(?:grade|gpa|cgpa|department|graduation year)\s*:',
          caseSensitive: false,
        ).hasMatch(clean) &&
        kind == CvSectionKind.projects &&
        clean.length < 110 &&
        !clean.contains(',') &&
        !RegExp(r'[.!?:;]$').hasMatch(clean) &&
        !clean.contains(':');
    var next = index + 1;
    while (next < lines.length && lines[next].text.trim().isEmpty) {
      next++;
    }
    final nextSpan = next < lines.length
        ? findDateSpan(lines[next].text)
        : null;
    final nextIsDate =
        nextSpan != null && removeDateSpan(lines[next].text, nextSpan).isEmpty;
    final afterNext = next + 1 < lines.length
        ? findDateSpan(lines[next + 1].text)
        : null;
    final titleBeforeSummary =
        builder?.bullets.isNotEmpty == true &&
        clean.length < 80 &&
        !RegExp(r'[.!?:;]$').hasMatch(clean) &&
        afterNext != null &&
        removeDateSpan(lines[next + 1].text, afterNext).isEmpty;
    final beginsRecord =
        dates != null ||
        styledRecord ||
        line.isHeadingStyle ||
        nextIsDate ||
        titleBeforeSummary ||
        (kind == CvSectionKind.experience &&
            _roleOrCompanyWords.hasMatch(clean) &&
            RegExp(r'\s[-|–—]\s|\sat\s').hasMatch(clean));
    if (builder != null && builder.bullets.isNotEmpty && !beginsRecord) {
      builder.bullets[builder.bullets.length - 1] += ' $clean';
      builder.links.addAll(line.links);
      continue;
    }
    if (builder != null &&
        ((builder.bullets.isNotEmpty && beginsRecord) ||
            line.isHeadingStyle ||
            styledRecord ||
            (builder.dates != null && dates == null && nextIsDate) ||
            (dates != null && builder.dates != null))) {
      close();
    }
    open ??= _EntryBuilder();
    final current = open!;
    current.links.addAll(line.links);
    if (dates != null &&
        line.tableCells.length >= 2 &&
        kind != CvSectionKind.skills &&
        kind != CvSectionKind.languages) {
      final titleCells = line.tableCells
          .where((cell) => findDateSpan(cell) == null)
          .toList();
      final dateCell = line.tableCells.firstWhere(
        (cell) => findDateSpan(cell) != null,
      );
      final location = removeDateSpan(
        dateCell,
        findDateSpan(dateCell)!,
      ).replaceFirst(RegExp(r'^[\s|,;\-–—]+'), '').trim();
      if (location.isNotEmpty) current.location = location;
      if (titleCells.isNotEmpty) clean = titleCells.join(' ');
    }
    if (kind != CvSectionKind.skills &&
        kind != CvSectionKind.languages &&
        line.tableCells.length >= 2 &&
        dates == null &&
        current.headerLines.isNotEmpty &&
        dates == null) {
      final last = line.tableCells.last.trim();
      if (_looksLikeLocation(last)) {
        current.location = last;
        clean = line.tableCells.take(line.tableCells.length - 1).join(' ');
      } else if (_looksLikeLocation(line.tableCells.first) ||
          line.tableCells.first.length <= 30 &&
              line.tableCells.first.split(RegExp(r'\s+')).length <= 3 &&
              !line.tableCells.first.contains(':')) {
        current.location = line.tableCells.first;
        clean = line.tableCells.skip(1).join(' ');
      }
    }
    if (current.headerLines.isNotEmpty && _looksLikeLocation(clean)) {
      current.location = clean;
      continue;
    }
    final graduation = kind == CvSectionKind.education
        ? RegExp(
            r'^Graduation Year\s*:\s*((?:19|20)\d{2})$',
            caseSensitive: false,
          ).firstMatch(clean)
        : null;
    if (graduation != null) {
      current.dates = DateSpan(
        raw: clean,
        endIso: graduation.group(1),
        isPrecise: true,
      );
      continue;
    }
    if (dates != null && current.dates == null) {
      current.dates = dates;
    }
    final description =
        RegExp(
          r'^(?:built|focus|developed|supported|currently|teaching|led|delivered|designed|implemented|managed|created|worked|responsible|participated)\b',
          caseSensitive: false,
        ).hasMatch(clean) ||
        clean.endsWith('.') ||
        clean.endsWith(':') ||
        clean.split(RegExp(r'\s+')).length > 14 ||
        RegExp(
          r'^(?:GPA|CGPA|Grade|Department)\s*:',
          caseSensitive: false,
        ).hasMatch(clean);
    if (current.headerLines.isEmpty ||
        current.headerLines.length < 2 &&
            current.bodyLines.isEmpty &&
            current.bullets.isEmpty &&
            !description) {
      current.headerLines.add(clean);
    } else {
      if (current.bodyLines.isNotEmpty &&
          !line.isBold &&
          !RegExp(
            r'^(?:GPA|CGPA|Grade|Department|Field(?: of study)?)\s*:',
            caseSensitive: false,
          ).hasMatch(current.bodyLines.last) &&
          !RegExp(r'[.!?:]$').hasMatch(current.bodyLines.last)) {
        current.bodyLines[current.bodyLines.length - 1] += ' $clean';
      } else {
        current.bodyLines.add(clean);
      }
    }
  }
  close();
  return entries;
}

class _EntryBuilder {
  final List<String> headerLines = [];
  final List<String> bullets = [];
  final List<String> bodyLines = [];
  final List<String> links = [];
  DateSpan? dates;
  String? location;
  bool listEntry = false;
  String? groupTitle;

  bool get hasContent =>
      headerLines.isNotEmpty || bullets.isNotEmpty || bodyLines.isNotEmpty;

  ParsedEntry build({required bool known}) {
    final hasDetail =
        dates != null || bullets.isNotEmpty || headerLines.length >= 2;
    final confidence = !known
        ? ImportConfidence.low
        : hasDetail
        ? ImportConfidence.high
        : ImportConfidence.medium;
    return ParsedEntry(
      headerLines: headerLines.toList(),
      bullets: bullets.toList(),
      bodyLines: bodyLines.toList(),
      dates: dates,
      location: location,
      links: links.toSet().toList(),
      groupTitle: groupTitle,
      confidence: confidence,
    );
  }
}
