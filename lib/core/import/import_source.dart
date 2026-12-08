import 'dart:convert';
import 'dart:typed_data';

import 'docx_import_reader.dart';
import 'import_models.dart';
import 'pdf_text_reader.dart';

/// Largest file accepted for import. CVs are small; this bounds memory use.
const int maxImportFileBytes = 10 * 1024 * 1024;

const _imageExtensions = {'png', 'jpg', 'jpeg', 'webp', 'heic', 'gif', 'bmp'};

/// Validates [bytes] against [fileName] and returns the detected format.
///
/// Both the extension and the file signature must agree, so a renamed binary
/// is rejected before any parser runs.
ImportFormat validateImportFile(String fileName, Uint8List bytes) {
  if (bytes.isEmpty) throw const ImportFailure(ImportFailureReason.empty);
  if (bytes.length > maxImportFileBytes) {
    throw const ImportFailure(ImportFailureReason.tooLarge);
  }
  final dot = fileName.lastIndexOf('.');
  final extension = dot < 0 ? '' : fileName.substring(dot + 1).toLowerCase();
  if (_imageExtensions.contains(extension)) {
    throw const ImportFailure(ImportFailureReason.imageOcrUnsupported);
  }
  final format = switch (extension) {
    'pdf' => ImportFormat.pdf,
    'docx' => ImportFormat.docx,
    'txt' => ImportFormat.txt,
    _ => throw const ImportFailure(ImportFailureReason.unsupportedFormat),
  };
  final signatureOk = switch (format) {
    ImportFormat.pdf => _startsWith(bytes, const [0x25, 0x50, 0x44, 0x46]),
    ImportFormat.docx => _startsWith(bytes, const [0x50, 0x4B, 0x03, 0x04]),
    ImportFormat.txt => true,
  };
  if (!signatureOk) throw const ImportFailure(ImportFailureReason.corrupted);
  return format;
}

/// Validates, extracts and returns the plain document structure.
ExtractedDocument readImportDocument(String fileName, Uint8List bytes) {
  final format = validateImportFile(fileName, bytes);
  try {
    final document = switch (format) {
      ImportFormat.pdf => readPdfDocument(bytes),
      ImportFormat.docx => readDocxDocument(bytes),
      ImportFormat.txt => readTxtDocument(bytes),
    };
    if (document.lines.every((line) => line.text.trim().isEmpty)) {
      throw const ImportFailure(ImportFailureReason.empty);
    }
    return document;
  } on ImportFailure {
    rethrow;
  } catch (_) {
    // Parser internals are never shown to the user or logged (they can contain
    // fragments of the CV).
    throw const ImportFailure(ImportFailureReason.corrupted);
  }
}

/// Reads a plain-text CV. Accepts UTF-8 (with or without BOM) and UTF-16 with
/// a BOM. Files containing NUL bytes are treated as binary and rejected.
ExtractedDocument readTxtDocument(Uint8List bytes) {
  String text;
  if (_startsWith(bytes, const [0xEF, 0xBB, 0xBF])) {
    text = utf8.decode(bytes.sublist(3), allowMalformed: true);
  } else if (_startsWith(bytes, const [0xFF, 0xFE])) {
    text = _decodeUtf16(bytes.sublist(2), littleEndian: true);
  } else if (_startsWith(bytes, const [0xFE, 0xFF])) {
    text = _decodeUtf16(bytes.sublist(2), littleEndian: false);
  } else {
    if (bytes.take(4096).contains(0)) {
      throw const ImportFailure(ImportFailureReason.corrupted);
    }
    text = utf8.decode(bytes);
  }
  final lines = <ExtractedLine>[];
  var previousBlank = false;
  for (final raw
      in text.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n')) {
    final line = raw.trimRight();
    final blank = line.trim().isEmpty;
    if (blank && previousBlank) continue;
    previousBlank = blank;
    lines.add(ExtractedLine(text: blank ? '' : line));
  }
  return ExtractedDocument(format: ImportFormat.txt, lines: lines);
}

String _decodeUtf16(Uint8List bytes, {required bool littleEndian}) {
  final units = <int>[];
  for (var i = 0; i + 1 < bytes.length; i += 2) {
    units.add(
      littleEndian
          ? bytes[i] | (bytes[i + 1] << 8)
          : (bytes[i] << 8) | bytes[i + 1],
    );
  }
  return String.fromCharCodes(units);
}

bool _startsWith(Uint8List bytes, List<int> prefix) {
  if (bytes.length < prefix.length) return false;
  for (var i = 0; i < prefix.length; i++) {
    if (bytes[i] != prefix[i]) return false;
  }
  return true;
}
