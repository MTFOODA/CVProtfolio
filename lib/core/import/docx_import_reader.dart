import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import 'import_models.dart';

/// Largest XML part read from a DOCX package (guards against zip bombs).
const int _maxDocumentXmlBytes = 20 * 1024 * 1024;

/// Archive-level limits checked before any entry is inflated.
const int _maxDocxEntries = 2000;
const int _maxDocxUncompressedBytes = 64 * 1024 * 1024;

/// Reads paragraphs and tables from `word/document.xml` in reading order.
///
/// Heading styles and list membership are kept as hints for the classifier.
/// Documents containing DTD or entity declarations are rejected outright.
ExtractedDocument readDocxDocument(Uint8List bytes) {
  final archive = ZipDecoder().decodeBytes(bytes);
  if (archive.files.length > _maxDocxEntries) {
    throw const ImportFailure(ImportFailureReason.tooComplex);
  }
  var declaredBytes = 0;
  for (final file in archive.files) {
    declaredBytes += file.size;
    if (declaredBytes > _maxDocxUncompressedBytes) {
      throw const ImportFailure(ImportFailureReason.tooComplex);
    }
  }
  final entry = archive.findFile('word/document.xml');
  if (entry == null) throw const ImportFailure(ImportFailureReason.corrupted);
  final data = entry.content as List<int>;
  if (data.length > _maxDocumentXmlBytes) {
    throw const ImportFailure(ImportFailureReason.tooLarge);
  }
  final xmlText = utf8.decode(data, allowMalformed: true);
  if (xmlText.contains('<!DOCTYPE') || xmlText.contains('<!ENTITY')) {
    throw const ImportFailure(ImportFailureReason.corrupted);
  }
  final document = XmlDocument.parse(xmlText);
  final body = _firstByLocalName(document.rootElement, 'body');
  if (body == null) throw const ImportFailure(ImportFailureReason.corrupted);

  final lines = <ExtractedLine>[];
  _readBlocks(body, lines);
  return ExtractedDocument(format: ImportFormat.docx, lines: lines);
}

void _readBlocks(XmlElement container, List<ExtractedLine> out) {
  for (final child in container.childElements) {
    switch (child.name.local) {
      case 'p':
        _readParagraph(child, out);
      case 'tbl':
        _readTable(child, out);
      case 'sdt':
        final content = _firstByLocalName(child, 'sdtContent');
        if (content != null) _readBlocks(content, out);
    }
  }
}

void _readParagraph(XmlElement paragraph, List<ExtractedLine> out) {
  final properties = _firstByLocalName(paragraph, 'pPr');
  final style = properties == null
      ? null
      : _firstByLocalName(properties, 'pStyle');
  final styleName = style == null ? '' : _attribute(style, 'val');
  final isHeading = RegExp(
    r'^(heading|title|subtitle)',
    caseSensitive: false,
  ).hasMatch(styleName);
  final isBullet =
      (properties != null && _firstByLocalName(properties, 'numPr') != null) ||
      RegExp(r'list', caseSensitive: false).hasMatch(styleName);

  final text = _paragraphText(paragraph);
  final pieces = text.split('\n');
  if (text.trim().isEmpty) {
    out.add(const ExtractedLine(text: ''));
    return;
  }
  for (final piece in pieces) {
    final value = piece.trim();
    if (value.isEmpty) continue;
    out.add(
      ExtractedLine(text: value, isHeadingStyle: isHeading, isBullet: isBullet),
    );
  }
}

void _readTable(XmlElement table, List<ExtractedLine> out) {
  for (final row in table.childElements.where((e) => e.name.local == 'tr')) {
    final cells = <String>[];
    for (final cell in row.childElements.where((e) => e.name.local == 'tc')) {
      final value = cell.descendants
          .whereType<XmlElement>()
          .where((e) => e.name.local == 'p')
          .map(_paragraphText)
          .map((t) => t.replaceAll('\n', ' ').trim())
          .where((t) => t.isNotEmpty)
          .join(' ');
      cells.add(value);
    }
    final filled = cells.where((c) => c.isNotEmpty).toList();
    if (filled.isEmpty) continue;
    out.add(ExtractedLine(text: filled.join(' | '), tableCells: cells));
  }
  out.add(const ExtractedLine(text: ''));
}

/// Concatenates runs in document order. Tabs become spaces and line breaks
/// become newlines, which [_readParagraph] splits into separate lines.
String _paragraphText(XmlElement paragraph) {
  final buffer = StringBuffer();
  for (final node in paragraph.descendants) {
    if (node is! XmlElement) continue;
    switch (node.name.local) {
      case 't':
        buffer.write(node.innerText);
      case 'tab':
        buffer.write(' ');
      case 'br':
        buffer.write('\n');
    }
  }
  return buffer.toString();
}

XmlElement? _firstByLocalName(XmlNode node, String name) {
  for (final element in node.descendants.whereType<XmlElement>()) {
    if (element.name.local == name) return element;
  }
  return null;
}

String _attribute(XmlElement element, String localName) {
  for (final attribute in element.attributes) {
    if (attribute.name.local == localName) return attribute.value;
  }
  return '';
}
