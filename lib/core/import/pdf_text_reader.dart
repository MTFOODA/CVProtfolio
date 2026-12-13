import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'arabic_text_recovery.dart';
import 'import_models.dart';

/// Resource budgets. A PDF that exceeds one of these is rejected as too
/// complex instead of being parsed to exhaustion.
const int maxPdfObjects = 100000;
const int maxPdfPages = 1000;
const int maxPdfDecodedBytes = 64 * 1024 * 1024;
const int maxPdfContentOperators = 2000000;
const int maxPdfFormDepth = 8;
const int maxPdfNestingDepth = 64;
const int maxExtractedTextChars = 2000000;
const Duration maxPdfProcessingTime = Duration(seconds: 15);

/// Extracts text from text-based PDFs without a native library.
///
/// Supported: classic and object-stream PDFs, Flate-compressed streams,
/// ToUnicode maps, simple fonts (WinAnsi approximation without ToUnicode),
/// two-byte Type0 fonts with ToUnicode, Form XObjects, current transformation
/// matrices, and Arabic presentation glyphs (see [recoverRunLogicalText]).
///
/// Reading order is layout-aware: runs are clustered into lines by baseline,
/// a vertical gutter splits two-column pages, and full-width lines separate
/// column bands. Not supported, and reported rather than guessed: encrypted
/// files, image-only pages (OCR is deferred), CID fonts without ToUnicode.
ExtractedDocument readPdfDocument(Uint8List bytes) {
  final text = latin1.decode(bytes);
  if (RegExp(r'/Encrypt\s+\d+\s+\d+\s+R|/Encrypt\s*<<').hasMatch(text)) {
    throw const ImportFailure(ImportFailureReason.encrypted);
  }
  final stopwatch = Stopwatch()..start();
  final store = _PdfStore(bytes, text, stopwatch)..load();
  final pages = store.pages();
  if (pages.isEmpty) throw const ImportFailure(ImportFailureReason.corrupted);

  final warnings = <ImportWarning>{};
  final extracted = <ExtractedLine>[];
  var textLength = 0;
  for (final page in pages) {
    final layout = store.layoutPage(page);
    warnings.addAll(layout.warnings);
    extracted.addAll(layout.lines);
    extracted.add(const ExtractedLine(text: ''));
    textLength += layout.lines.fold<int>(
      0,
      (sum, line) => sum + line.text.length + 1,
    );
    if (textLength > maxExtractedTextChars) {
      warnings.add(ImportWarning.textTruncated);
      break;
    }
  }
  if (extracted
          .map((line) => line.text)
          .join()
          .replaceAll(RegExp(r'\s'), '')
          .length <
      10) {
    throw const ImportFailure(ImportFailureReason.noExtractableText);
  }
  final lines = <ExtractedLine>[];
  var previousBlank = false;
  for (final raw in extracted) {
    final line = raw.text
        .replaceAll(RegExp(r' +'), ' ')
        .trim()
        .replaceFirstMapped(RegExp(r'^([A-Za-z])\s*•\s*'), (m) => '• ${m[1]}')
        .replaceFirst(RegExp(r'^•\s*'), '• ');
    final blank = line.isEmpty;
    if (blank && previousBlank) continue;
    previousBlank = blank;
    final cells = line
        .split('\t')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    lines.add(
      ExtractedLine(
        text: line,
        isBullet: _looksLikeBullet(line),
        isBold: raw.isBold,
        tableCells: cells.length > 1 ? cells : const [],
        links: raw.links,
        linkLabels: raw.linkLabels,
      ),
    );
  }
  return ExtractedDocument(
    format: ImportFormat.pdf,
    lines: lines,
    warnings: warnings.toList(),
  );
}

bool _looksLikeBullet(String line) => RegExp(r'^[•·▪‣◦●\-–]\s+').hasMatch(line);

/// A parsed PDF name, e.g. `/Font`.
class _PdfName {
  const _PdfName(this.value);
  final String value;
}

/// An indirect reference such as `12 0 R`.
class _PdfRef {
  const _PdfRef(this.number);
  final int number;
}

/// A bare keyword: an operator in a content stream or a structural token.
class _PdfKeyword {
  const _PdfKeyword(this.value);
  final String value;
}

/// A PDF string as raw bytes (literal or hex).
class _PdfBytes {
  const _PdfBytes(this.data);
  final Uint8List data;
}

class _PdfObject {
  const _PdfObject(this.value, this.rawStream, this.dict);
  final Object? value;
  final Uint8List? rawStream;
  final Map<String, Object?>? dict;
}

class _PageInfo {
  const _PageInfo(this.dict, this.resources);
  final Map<String, Object?> dict;
  final Map<String, Object?> resources;
}

class _Font {
  const _Font({
    required this.twoByte,
    required this.toUnicode,
    required this.usable,
    this.widths = const {},
    this.defaultWidth = 500,
    this.isBold = false,
  });
  final bool twoByte;
  final Map<int, String> toUnicode;
  final bool usable;
  final bool isBold;

  /// Glyph advance widths in 1/1000 em, keyed by character code.
  final Map<int, double> widths;
  final double defaultWidth;
}

/// One positioned piece of text, in device space.
class _Run {
  _Run({
    required this.text,
    required this.x,
    required this.y,
    required this.size,
    required this.width,
    this.isBold = false,
  });
  final String text;
  final bool isBold;
  final double x;
  final double y;
  final double size;

  /// Advance width of the run in device units, from the font's glyph widths.
  final double width;
  final List<String> links = [];
  final Map<String, String> linkLabels = {};
}

class _PageLayout {
  const _PageLayout(this.lines, this.warnings);
  final List<ExtractedLine> lines;
  final Set<ImportWarning> warnings;
}

/// Mutable state shared while interpreting one page, including its forms.
class _PageState {
  final List<_Run> runs = [];
  int operators = 0;
  int undecodableRuns = 0;
}

class _PdfStore {
  _PdfStore(this._bytes, this._text, this._clock);

  final Uint8List _bytes;
  final String _text;
  final Stopwatch _clock;
  final Map<int, _PdfObject> _objects = {};
  final Map<String, _Font> _fonts = {};
  int _decodedBytes = 0;

  static final _objHeader = RegExp(r'(\d+)\s+(\d+)\s+obj\b');

  void _checkTime() {
    if (_clock.elapsed > maxPdfProcessingTime) {
      throw const ImportFailure(ImportFailureReason.tooComplex);
    }
  }

  void load() {
    final headers = _objHeader.allMatches(_text).toList();
    if (headers.length > maxPdfObjects) {
      throw const ImportFailure(ImportFailureReason.tooComplex);
    }
    for (var i = 0; i < headers.length; i++) {
      _checkTime();
      final match = headers[i];
      final number = int.parse(match.group(1)!);
      final end = i + 1 < headers.length ? headers[i + 1].start : _text.length;
      final body = _text.substring(match.end, end);
      final streamStart = RegExp(r'\bstream\r?\n').firstMatch(body);
      if (streamStart != null) {
        final dict = _asDict(_parseFirst(body.substring(0, streamStart.start)));
        final dataStart = match.end + streamStart.end;
        final endIndex = _text.indexOf('endstream', dataStart);
        if (endIndex < 0) continue;
        var dataEnd = endIndex;
        if (dataEnd > dataStart && _text.codeUnitAt(dataEnd - 1) == 0x0A) {
          dataEnd--;
        }
        if (dataEnd > dataStart && _text.codeUnitAt(dataEnd - 1) == 0x0D) {
          dataEnd--;
        }
        final raw = Uint8List.sublistView(_bytes, dataStart, dataEnd);
        _objects[number] = _PdfObject(dict, raw, dict);
      } else {
        final value = _parseFirst(body);
        _objects[number] = _PdfObject(value, null, _asDict(value));
      }
    }
    _loadObjectStreams();
  }

  void _loadObjectStreams() {
    final streams = _objects.entries
        .where((e) => _nameOf(e.value.dict?['Type']) == 'ObjStm')
        .toList();
    for (final entry in streams) {
      _checkTime();
      final dict = entry.value.dict!;
      final decoded = _decodedStream(entry.value);
      if (decoded == null) continue;
      final count = _intOf(dict['N']) ?? 0;
      final first = _intOf(dict['First']) ?? 0;
      final header = latin1.decode(
        decoded.sublist(0, first.clamp(0, decoded.length)),
      );
      final numbers = RegExp(r'\d+')
          .allMatches(header)
          .map((m) => int.parse(m.group(0)!))
          .toList();
      for (var i = 0; i + 1 < numbers.length && i ~/ 2 < count; i += 2) {
        final objectNumber = numbers[i];
        final start = first + numbers[i + 1];
        if (start >= decoded.length || _objects.containsKey(objectNumber)) {
          continue;
        }
        final value = _parseFirst(latin1.decode(decoded.sublist(start)));
        _objects[objectNumber] = _PdfObject(value, null, _asDict(value));
      }
    }
  }

  /// Pages in document order, with resources inherited from the page tree.
  List<_PageInfo> pages() {
    final root = _objects.values
        .map((o) => o.dict)
        .whereType<Map<String, Object?>>()
        .firstWhere(
          (d) => _nameOf(d['Type']) == 'Catalog',
          orElse: () => const <String, Object?>{},
        );
    final result = <_PageInfo>[];
    final visited = <int>{};
    final pagesRef = root['Pages'];
    if (pagesRef != null) {
      _walk(pagesRef, const <String, Object?>{}, result, 0, visited);
    }
    if (result.isEmpty) {
      for (final object in _objects.values) {
        if (_nameOf(object.dict?['Type']) == 'Page') {
          result.add(_PageInfo(object.dict!, const <String, Object?>{}));
        }
      }
    }
    return result;
  }

  void _walk(
    Object? node,
    Map<String, Object?> inherited,
    List<_PageInfo> out,
    int depth,
    Set<int> visited,
  ) {
    if (depth > 64 || out.length >= maxPdfPages) {
      if (out.length >= maxPdfPages) {
        throw const ImportFailure(ImportFailureReason.tooComplex);
      }
      return;
    }
    if (node is _PdfRef && !visited.add(node.number)) return;
    final dict = _resolveDict(node);
    if (dict == null) return;
    final resources = _resolveDict(dict['Resources']) ?? inherited;
    if (_nameOf(dict['Type']) == 'Page') {
      out.add(_PageInfo(dict, resources));
      return;
    }
    final kids = _resolve(dict['Kids']);
    if (kids is List) {
      for (final kid in kids) {
        _walk(kid, resources, out, depth + 1, visited);
      }
    }
  }

  /// Interprets one page and returns its laid-out text.
  _PageLayout layoutPage(_PageInfo page) {
    final state = _PageState();
    final contents = _resolve(page.dict['Contents']);
    final streams = <Uint8List>[];
    if (contents is List) {
      for (final ref in contents) {
        final data = _streamOf(ref);
        if (data != null) streams.add(data);
      }
    } else {
      final data = _streamOf(page.dict['Contents']);
      if (data != null) streams.add(data);
    }
    for (final stream in streams) {
      _interpret(stream, page.resources, _identityMatrix, 0, state);
    }
    _anchorPageLinks(page, state.runs);
    final warnings = <ImportWarning>{};
    if (state.undecodableRuns > 0) warnings.add(ImportWarning.undecodableText);
    return _layoutRuns(state.runs, warnings);
  }

  void _anchorPageLinks(_PageInfo page, List<_Run> runs) {
    final annotations = _resolve(page.dict['Annots']);
    if (annotations is! List) return;
    for (final item in annotations) {
      final annotation = _resolveDict(item);
      final action = _resolveDict(annotation?['A']);
      final uri = _resolve(action?['URI']);
      final rect = _resolve(annotation?['Rect']);
      if (uri is _PdfBytes &&
          rect is List &&
          rect.length == 4 &&
          rect.every((n) => n is num)) {
        final link = utf8.decode(uri.data, allowMalformed: true);
        if (link.startsWith('https://') ||
            link.startsWith('http://') ||
            link.startsWith('mailto:') ||
            link.startsWith('tel:')) {
          final left = math.min(
            (rect[0] as num).toDouble(),
            (rect[2] as num).toDouble(),
          );
          final right = math.max(
            (rect[0] as num).toDouble(),
            (rect[2] as num).toDouble(),
          );
          final bottom = math.min(
            (rect[1] as num).toDouble(),
            (rect[3] as num).toDouble(),
          );
          final top = math.max(
            (rect[1] as num).toDouble(),
            (rect[3] as num).toDouble(),
          );
          final candidates = runs
              .where(
                (run) =>
                    run.text.trim().isNotEmpty &&
                    run.x + run.width >= left - 1 &&
                    run.x <= right + 1 &&
                    run.y >= bottom - 1 &&
                    run.y <= top + 1,
              )
              .toList();
          if (candidates.isEmpty) {
            candidates.addAll(
              runs.where(
                (run) =>
                    run.text.trim().isNotEmpty &&
                    run.y >= bottom - run.size * .6 &&
                    run.y <= top + run.size * .6 &&
                    math.max(
                          0,
                          math.max(left - (run.x + run.width), run.x - right),
                        ) <=
                        run.size * 3,
              ),
            );
          }
          if (candidates.isEmpty) continue;
          // Compare text centres rather than baselines: annotation rectangles
          // often cover the neighbouring line's descenders as well.
          final centre = (bottom + top) / 2;
          candidates.sort(
            (a, b) => (a.y + a.size * .25 - centre).abs().compareTo(
              (b.y + b.size * .25 - centre).abs(),
            ),
          );
          final anchor = candidates.first;
          if (!anchor.links.contains(link)) anchor.links.add(link);
          final labelRuns =
              candidates
                  .where((run) => (run.y - anchor.y).abs() <= anchor.size * .5)
                  .toList()
                ..sort((a, b) => a.x.compareTo(b.x));
          final label = labelRuns
              .map((run) => run.text)
              .join()
              .trim()
              .replaceAll(RegExp(r'^\|+|\|+$'), '')
              .trim();
          if (label.isNotEmpty) anchor.linkLabels[link] = label;
        }
      }
    }
  }

  static const List<double> _identityMatrix = [1, 0, 0, 1, 0, 0];

  /// Runs content-stream operators, recursing into Form XObjects.
  void _interpret(
    Uint8List data,
    Map<String, Object?> resources,
    List<double> ctm,
    int formDepth,
    _PageState state,
  ) {
    final fontDict =
        _resolveDict(resources['Font']) ?? const <String, Object?>{};
    final xObjects =
        _resolveDict(resources['XObject']) ?? const <String, Object?>{};
    var font = const _Font(twoByte: false, toUnicode: {}, usable: true);
    var fontSize = 10.0;
    var textX = 0.0;
    var textY = 0.0;
    var matrix = List<double>.of(ctm);
    final graphicsStack = <List<double>>[];
    final operands = <Object?>[];
    final lexer = _Lexer(latin1.decode(data));

    while (!lexer.atEnd) {
      final token = _readValue(lexer);
      if (token == _eof) break;
      if (token is! _PdfKeyword || _isStructural(token.value)) {
        operands.add(token);
        continue;
      }
      state.operators++;
      if (state.operators > maxPdfContentOperators) {
        throw const ImportFailure(ImportFailureReason.tooComplex);
      }
      if (state.operators % 4096 == 0) _checkTime();

      switch (token.value) {
        case 'q':
          graphicsStack.add(List<double>.of(matrix));
        case 'Q':
          if (graphicsStack.isNotEmpty) matrix = graphicsStack.removeLast();
        case 'cm':
          if (operands.length >= 6) {
            matrix = _multiply(_numbers(operands, 6), matrix);
          }
        case 'BT':
          textX = 0;
          textY = 0;
        case 'Tf':
          final name = operands.isNotEmpty && operands.first is _PdfName
              ? (operands.first as _PdfName).value
              : '';
          font = _fontFor(fontDict[name]) ?? font;
          if (operands.length >= 2 && operands[1] is num) {
            fontSize = (operands[1] as num).toDouble();
          }
        case 'Tm':
          if (operands.length >= 6) {
            final values = _numbers(operands, 6);
            textX = values[4];
            textY = values[5];
          }
        case 'Td' || 'TD':
          if (operands.length >= 2) {
            final values = _numbers(operands, 2);
            textX += values[0];
            textY += values[1];
          }
        case 'T*':
          textY -= fontSize * 1.2;
        case 'Tj':
          _show(
            operands.isEmpty ? null : operands.last,
            font,
            fontSize,
            matrix,
            textX,
            textY,
            state,
          );
        case "'" || '"':
          textY -= fontSize * 1.2;
          _show(
            operands.isEmpty ? null : operands.last,
            font,
            fontSize,
            matrix,
            textX,
            textY,
            state,
          );
        case 'TJ':
          final parts = operands.isNotEmpty && operands.last is List
              ? operands.last as List
              : const <Object?>[];
          final buffer = StringBuffer();
          var emWidth = 0.0;
          for (final part in parts) {
            if (part is _PdfBytes) {
              buffer.write(_decode(part, font));
              emWidth += _emWidth(part, font);
              if (!font.usable && part.data.isNotEmpty) state.undecodableRuns++;
            } else if (part is num) {
              // Kerning moves the pen by -n/1000 em; large negative values are word gaps.
              emWidth -= part / 1000;
              if (part < -180) buffer.write(' ');
            }
          }
          _addRun(
            buffer.toString(),
            fontSize,
            matrix,
            textX,
            textY,
            state,
            emWidth,
            font.isBold,
          );
        case 'Do':
          if (formDepth < maxPdfFormDepth && operands.isNotEmpty) {
            final name = operands.last is _PdfName
                ? (operands.last as _PdfName).value
                : '';
            final form = _xObjectNamed(xObjects, name);
            if (form != null && _nameOf(form.dict?['Subtype']) == 'Form') {
              final formData = _decodedStream(form);
              if (formData != null) {
                final formMatrix = _numbersOrIdentity(form.dict?['Matrix']);
                final formResources =
                    _resolveDict(form.dict?['Resources']) ?? resources;
                _interpret(
                  formData,
                  formResources,
                  _multiply(formMatrix, matrix),
                  formDepth + 1,
                  state,
                );
              }
            }
          }
      }
      operands.clear();
    }
  }

  _PdfObject? _xObjectNamed(Map<String, Object?> xObjects, String name) {
    final ref = xObjects[name];
    if (ref is! _PdfRef) return null;
    return _objects[ref.number];
  }

  List<double> _numbersOrIdentity(Object? value) {
    final resolved = _resolve(value);
    if (resolved is List && resolved.length >= 6) {
      return [for (final v in resolved.take(6)) v is num ? v.toDouble() : 0.0];
    }
    return _identityMatrix;
  }

  void _show(
    Object? operand,
    _Font font,
    double size,
    List<double> matrix,
    double x,
    double y,
    _PageState state,
  ) {
    if (operand is! _PdfBytes) return;
    final text = _decode(operand, font);
    if (!font.usable && operand.data.isNotEmpty) state.undecodableRuns++;
    _addRun(
      text,
      size,
      matrix,
      x,
      y,
      state,
      _emWidth(operand, font),
      font.isBold,
    );
  }

  /// Advance width of [operand] in em, from the font's glyph widths.
  double _emWidth(_PdfBytes operand, _Font font) {
    final data = operand.data;
    var total = 0.0;
    if (font.twoByte) {
      for (var i = 0; i + 1 < data.length; i += 2) {
        total += font.widths[(data[i] << 8) | data[i + 1]] ?? font.defaultWidth;
      }
    } else {
      for (final byte in data) {
        total += font.widths[byte] ?? font.defaultWidth;
      }
    }
    return total / 1000;
  }

  void _addRun(
    String text,
    double size,
    List<double> matrix,
    double x,
    double y,
    _PageState state,
    double emWidth,
    bool isBold,
  ) {
    if (text.trim().isEmpty) return;
    final deviceX = matrix[0] * x + matrix[2] * y + matrix[4];
    final deviceY = matrix[1] * x + matrix[3] * y + matrix[5];
    final scale = math.sqrt(
      (matrix[0] * matrix[3] - matrix[1] * matrix[2]).abs(),
    );
    final factor = scale == 0 ? 1.0 : scale;
    state.runs.add(
      _Run(
        text: text,
        x: deviceX,
        y: deviceY,
        size: math.max(1.0, size * factor),
        width: emWidth * size * factor,
        isBold: isBold,
      ),
    );
  }

  List<double> _numbers(List<Object?> operands, int count) {
    final start = operands.length - count;
    return [
      for (var i = 0; i < count; i++)
        operands[start + i] is num
            ? (operands[start + i] as num).toDouble()
            : 0.0,
    ];
  }

  /// Product of two affine matrices `a` then `b` (PDF row-vector convention).
  static List<double> _multiply(List<double> a, List<double> b) => [
    a[0] * b[0] + a[1] * b[2],
    a[0] * b[1] + a[1] * b[3],
    a[2] * b[0] + a[3] * b[2],
    a[2] * b[1] + a[3] * b[3],
    a[4] * b[0] + a[5] * b[2] + b[4],
    a[4] * b[1] + a[5] * b[3] + b[5],
  ];

  _Font? _fontFor(Object? ref) {
    final dict = _resolveDict(ref);
    if (dict == null) return null;
    final key = ref is _PdfRef
        ? 'ref${ref.number}'
        : 'inline${identityHashCode(dict)}';
    return _fonts.putIfAbsent(key, () => _buildFont(dict));
  }

  _Font _buildFont(Map<String, Object?> dict) {
    final bold = RegExp(
      r'bold|black|semibold|demi',
      caseSensitive: false,
    ).hasMatch(_nameOf(dict['BaseFont']) ?? '');
    final subtype = _nameOf(dict['Subtype']);
    final toUnicodeStream = _streamOf(dict['ToUnicode']);
    final map = toUnicodeStream == null
        ? null
        : _parseToUnicode(toUnicodeStream);
    if (subtype == 'Type0') {
      final descendants = _resolve(dict['DescendantFonts']);
      final cidFont = descendants is List && descendants.isNotEmpty
          ? _resolveDict(descendants.first)
          : null;
      return _Font(
        twoByte: true,
        isBold: bold,
        toUnicode: map ?? const {},
        usable: map != null && map.isNotEmpty && cidFont != null,
        widths: cidFont == null ? const {} : _cidWidths(cidFont),
        defaultWidth: (_intOf(cidFont?['DW']) ?? 1000).toDouble(),
      );
    }
    return _Font(
      twoByte: false,
      isBold: bold,
      toUnicode: map ?? const {},
      usable: true,
      widths: _simpleWidths(dict),
    );
  }

  /// Widths of a simple font: `/FirstChar` plus the `/Widths` array.
  Map<int, double> _simpleWidths(Map<String, Object?> dict) {
    final first = _intOf(dict['FirstChar']) ?? 0;
    final widths = _resolve(dict['Widths']);
    if (widths is! List) return const {};
    return {
      for (var i = 0; i < widths.length; i++)
        if (_resolve(widths[i]) is num)
          first + i: (_resolve(widths[i]) as num).toDouble(),
    };
  }

  /// Widths of a CID font from its `/W` array (`c [w ...]` or `first last w`).
  Map<int, double> _cidWidths(Map<String, Object?> cidFont) {
    final entries = _resolve(cidFont['W']);
    final result = <int, double>{};
    if (entries is! List) return result;
    var i = 0;
    while (i < entries.length) {
      final start = _resolve(entries[i]);
      if (start is! num) {
        i++;
        continue;
      }
      final next = i + 1 < entries.length ? _resolve(entries[i + 1]) : null;
      if (next is List) {
        for (var k = 0; k < next.length; k++) {
          final width = _resolve(next[k]);
          if (width is num) result[start.toInt() + k] = width.toDouble();
        }
        i += 2;
      } else if (next is num && i + 2 < entries.length) {
        final width = _resolve(entries[i + 2]);
        if (width is num) {
          final last = next.toInt();
          for (
            var code = start.toInt();
            code <= last && code - start.toInt() < 65536;
            code++
          ) {
            result[code] = width.toDouble();
          }
        }
        i += 3;
      } else {
        i++;
      }
    }
    return result;
  }

  String _decode(_PdfBytes operand, _Font font) {
    if (!font.usable) return '';
    final data = operand.data;
    final buffer = StringBuffer();
    if (font.twoByte) {
      for (var i = 0; i + 1 < data.length; i += 2) {
        buffer.write(font.toUnicode[(data[i] << 8) | data[i + 1]] ?? '');
      }
    } else {
      for (final byte in data) {
        buffer.write(font.toUnicode[byte] ?? _winAnsi(byte));
      }
    }
    return buffer.toString();
  }

  /// Parses bfchar and bfrange sections of a ToUnicode CMap.
  Map<int, String> _parseToUnicode(Uint8List data) {
    final text = latin1.decode(data);
    final map = <int, String>{};
    for (final section in RegExp(
      r'beginbfchar(.*?)endbfchar',
      dotAll: true,
    ).allMatches(text)) {
      final pairs = RegExp(r'<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]*)>')
          .allMatches(section.group(1)!);
      for (final pair in pairs) {
        map[int.parse(pair.group(1)!, radix: 16)] = _utf16Hex(pair.group(2)!);
      }
    }
    for (final section in RegExp(
      r'beginbfrange(.*?)endbfrange',
      dotAll: true,
    ).allMatches(text)) {
      final body = section.group(1)!;
      final entries = RegExp(
        r'<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>\s*(<([0-9A-Fa-f]*)>|\[([^\]]*)\])',
      ).allMatches(body);
      for (final entry in entries) {
        final low = int.parse(entry.group(1)!, radix: 16);
        final high = int.parse(entry.group(2)!, radix: 16);
        if (high < low || high - low > 65535) continue;
        if (entry.group(4) != null) {
          final start = _utf16Hex(entry.group(4)!).runes.toList();
          if (start.isEmpty) continue;
          for (var code = low; code <= high; code++) {
            map[code] = String.fromCharCode(start.last + code - low);
          }
        } else {
          final items = RegExp(r'<([0-9A-Fa-f]*)>')
              .allMatches(entry.group(5)!)
              .toList();
          for (var i = 0; i < items.length && low + i <= high; i++) {
            map[low + i] = _utf16Hex(items[i].group(1)!);
          }
        }
      }
    }
    return map;
  }

  /// Decodes a big-endian UTF-16 hex string as used by ToUnicode maps.
  static String _utf16Hex(String hex) {
    final clean = hex.length.isOdd ? '${hex}0' : hex;
    final units = <int>[];
    for (var i = 0; i + 4 <= clean.length; i += 4) {
      units.add(int.parse(clean.substring(i, i + 4), radix: 16));
    }
    return String.fromCharCodes(units);
  }

  /// Approximates WinAnsi (Windows-1252) for simple fonts without ToUnicode.
  static String _winAnsi(int byte) {
    if (byte >= 0x20 && byte <= 0x7E) return String.fromCharCode(byte);
    if (byte >= 0xA0) return String.fromCharCode(byte);
    const specials = {
      0x80: '\u20AC',
      0x85: '\u2026',
      0x91: '\u2018',
      0x92: '\u2019',
      0x93: '\u201C',
      0x94: '\u201D',
      0x95: '\u2022',
      0x96: '\u2013',
      0x97: '\u2014',
    };
    return specials[byte] ?? '';
  }

  Uint8List? _streamOf(Object? ref) {
    final object = ref is _PdfRef ? _objects[ref.number] : null;
    if (object == null || object.rawStream == null) return null;
    return _decodedStream(object);
  }

  Uint8List? _decodedStream(_PdfObject object) {
    final raw = object.rawStream;
    if (raw == null) return null;
    final filter = _resolve(object.dict?['Filter']);
    final names = filter is List
        ? filter.map(_nameOf).toList()
        : [_nameOf(filter)];
    if (names.isEmpty || names.first == null) return raw;
    if (names.first == 'FlateDecode' || names.first == 'Fl') {
      try {
        final decoded = ZLibDecoder().decodeBytes(raw);
        _decodedBytes += decoded.length;
        if (decoded.length > maxPdfDecodedBytes ||
            _decodedBytes > maxPdfDecodedBytes) {
          throw const ImportFailure(ImportFailureReason.tooComplex);
        }
        return Uint8List.fromList(decoded);
      } on ImportFailure {
        rethrow;
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  Object? _resolve(Object? value) {
    if (value is _PdfRef) return _objects[value.number]?.value;
    return value;
  }

  Map<String, Object?>? _resolveDict(Object? value) {
    final resolved = _resolve(value);
    return resolved is Map<String, Object?> ? resolved : null;
  }

  Map<String, Object?>? _asDict(Object? value) =>
      value is Map<String, Object?> ? value : null;

  String? _nameOf(Object? value) {
    final resolved = _resolve(value);
    return resolved is _PdfName ? resolved.value : null;
  }

  int? _intOf(Object? value) {
    final resolved = _resolve(value);
    return resolved is num ? resolved.toInt() : null;
  }

  Object? _parseFirst(String text) => _readValue(_Lexer(text));

  static bool _isStructural(String keyword) =>
      keyword == 'true' ||
      keyword == 'false' ||
      keyword == 'null' ||
      keyword == 'obj' ||
      keyword == 'endobj';

  static const Object _eof = Object();

  /// Reads one value. Returns [_eof] at end of input and a [_PdfKeyword] for
  /// operators. Dictionaries become `Map<String, Object?>`, arrays become
  /// `List<Object?>`, and `n g R` becomes a [_PdfRef].
  static Object? _readValue(_Lexer lexer, [int depth = 0]) {
    if (depth > maxPdfNestingDepth) {
      throw const ImportFailure(ImportFailureReason.tooComplex);
    }
    final token = lexer.next();
    if (token == null) return _eof;
    if (token is _PdfKeyword) {
      switch (token.value) {
        case '<<':
          final map = <String, Object?>{};
          while (true) {
            final key = _readValue(lexer, depth + 1);
            if (key == _eof || (key is _PdfKeyword && key.value == '>>')) break;
            if (key is! _PdfName) continue;
            map[key.value] = _readValue(lexer, depth + 1);
          }
          return map;
        case '[':
          final list = <Object?>[];
          while (true) {
            final item = _readValue(lexer, depth + 1);
            if (item == _eof || (item is _PdfKeyword && item.value == ']')) {
              break;
            }
            list.add(item);
          }
          return list;
        case 'true':
          return true;
        case 'false':
          return false;
        case 'null':
          return null;
      }
      return token;
    }
    if (token is int) {
      final save = lexer.position;
      final generation = lexer.next();
      final marker = lexer.next();
      if (generation is int && marker is _PdfKeyword && marker.value == 'R') {
        return _PdfRef(token);
      }
      lexer.position = save;
    }
    return token;
  }

  /// Lays out one page's runs. See the library comment for the strategy.
  _PageLayout _layoutRuns(List<_Run> runs, Set<ImportWarning> warnings) {
    if (runs.isEmpty) return _PageLayout(const [], warnings);

    final placed = <_Placed>[];
    var recoveredArabic = false;
    for (final run in runs) {
      final logical = recoverRunLogicalText(run.text);
      if (logical != run.text) recoveredArabic = true;
      placed.add(
        _Placed(
          logical,
          run.x,
          run.y,
          run.size,
          run.width > 0 ? run.width : logical.runes.length * run.size * 0.5,
          run.links,
          run.linkLabels,
          run.isBold,
        ),
      );
    }
    if (recoveredArabic) warnings.add(ImportWarning.arabicGlyphsRecovered);

    final minX = placed.map((p) => p.x).reduce(math.min);
    final maxX = placed.map((p) => p.x + p.width).reduce(math.max);
    final pageWidth = math.max(1.0, maxX - minX);
    final medianSize = _median(placed.map((p) => p.size).toList());

    final gutter = _findGutter(placed, minX, pageWidth, medianSize);
    if (gutter == null) {
      return _PageLayout(
        _textOfLines(_clusterLines(placed), medianSize),
        warnings,
      );
    }
    warnings.add(ImportWarning.columnsReadInOrder);

    final spanning = placed
        .where((p) => p.x < gutter && p.x + p.width > gutter)
        .toList();
    final left = placed.where((p) => p.x + p.width <= gutter).toList();
    final right = placed.where((p) => p.x >= gutter).toList();
    final spanLines = _clusterLines(spanning);
    final rightFirst = _isRightToLeftText(placed.map((p) => p.text).join(' '));

    final out = <ExtractedLine>[];
    for (var band = 0; band <= spanLines.length; band++) {
      final top = band == 0 ? double.infinity : spanLines[band - 1].first.y;
      final bottom = band == spanLines.length
          ? double.negativeInfinity
          : spanLines[band].first.y;
      bool inBand(_Placed p) => p.y < top && p.y >= bottom;
      final leftLines = _clusterLines(left.where(inBand).toList());
      final rightLines = _clusterLines(right.where(inBand).toList());
      final columns = rightFirst
          ? [rightLines, leftLines]
          : [leftLines, rightLines];
      for (final column in columns) {
        final text = _textOfLines(column, medianSize);
        out.addAll(text);
      }
      if (band < spanLines.length) {
        final text = _textOfLines([spanLines[band]], medianSize);
        out.addAll(text);
      }
    }
    return _PageLayout(out, warnings);
  }

  static bool _isRightToLeftText(String text) => isRightToLeftText(text);

  /// Finds a vertical gutter between two text columns, or null.
  double? _findGutter(
    List<_Placed> placed,
    double minX,
    double pageWidth,
    double medianSize,
  ) {
    // Very wide runs (headings, paragraphs) must not hide the gutter.
    final candidates = placed.where((p) => p.width <= pageWidth * 0.45).toList()
      ..sort((a, b) => a.x.compareTo(b.x));
    if (candidates.length < 8) return null;
    var reach = candidates.first.x + candidates.first.width;
    double? bestStart;
    double bestWidth = 0;
    for (final p in candidates.skip(1)) {
      if (p.x > reach) {
        final gap = p.x - reach;
        final centre = reach + gap / 2;
        final inMiddle =
            centre > minX + pageWidth * 0.25 &&
            centre < minX + pageWidth * 0.75;
        if (inMiddle &&
            gap >= math.max(2 * medianSize, pageWidth * 0.03) &&
            gap > bestWidth) {
          bestWidth = gap;
          bestStart = reach;
        }
      }
      reach = math.max(reach, p.x + p.width);
    }
    if (bestStart == null) return null;
    final gutter = bestStart + bestWidth / 2;
    final leftCount = placed.where((p) => p.x + p.width <= gutter).length;
    final rightCount = placed.where((p) => p.x >= gutter).length;
    if (leftCount < 4 || rightCount < 4) return null;
    return gutter;
  }

  /// Groups runs into lines by baseline, each line ordered by reading direction.
  List<_Line> _clusterLines(List<_Placed> runs) {
    final sorted = [...runs]..sort((a, b) => b.y.compareTo(a.y));
    final lines = <_Line>[];
    for (final run in sorted) {
      if (lines.isNotEmpty) {
        final current = lines.last;
        if ((current.y - run.y).abs() <= math.max(1.0, current.size * 0.5)) {
          current.runs.add(run);
          continue;
        }
      }
      lines.add(_Line(run.y, run.size, [run]));
    }
    return lines;
  }

  List<ExtractedLine> _textOfLines(List<_Line> lines, double medianSize) {
    final out = <ExtractedLine>[];
    for (var index = 0; index < lines.length; index++) {
      final line = lines[index];
      final text = _lineText(line, medianSize);
      if (text.isNotEmpty) {
        // A wrapped cell in a three-column list keeps its own column. Without
        // this, the continuation becomes a separate skill (e.g. "Retrieval").
        if (index > 0 && out.isNotEmpty && !text.contains('\t')) {
          final previous = lines[index - 1];
          final cells = out.last.text.split('\t');
          if (cells.length >= 3 && previous.y - line.y <= medianSize * 1.5) {
            final runs = [...previous.runs]..sort((a, b) => a.x.compareTo(b.x));
            final starts = <double>[runs.first.x];
            for (var i = 1; i < runs.length; i++) {
              if (runs[i].x - (runs[i - 1].x + runs[i - 1].width) >
                  1.8 * math.max(runs[i].size, runs[i - 1].size)) {
                starts.add(runs[i].x);
              }
            }
            final x = line.runs.map((run) => run.x).reduce(math.min);
            final column = starts.indexWhere(
              (start) => (start - x).abs() < medianSize,
            );
            if (starts.length == cells.length && column >= 0) {
              cells[column] += ' $text';
              final last = out.removeLast();
              out.add(
                ExtractedLine(
                  text: cells.join('\t'),
                  links: {
                    ...last.links,
                    ...line.runs.expand((run) => run.links),
                  }.toList(),
                  linkLabels: {
                    ...last.linkLabels,
                    for (final run in line.runs) ...run.linkLabels,
                  },
                  isBold: last.isBold,
                ),
              );
              continue;
            }
          }
        }
        out.add(
          ExtractedLine(
            text: text,
            isBold: ([...line.runs]..sort((a, b) => a.x.compareTo(b.x)))
                .firstWhere(
                  (run) =>
                      RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(run.text),
                  orElse: () => line.runs.first,
                )
                .isBold,
            links: line.runs.expand((run) => run.links).toSet().toList(),
            linkLabels: {for (final run in line.runs) ...run.linkLabels},
          ),
        );
      }
    }
    return out;
  }

  /// Joins runs of one line. Right-to-left lines read from the right edge.
  String _lineText(_Line line, double medianSize) {
    final joined = line.runs.map((r) => r.text).join(' ');
    final rtl = _isRightToLeftText(joined);
    final runs = [...line.runs]
      ..sort((a, b) => rtl ? b.x.compareTo(a.x) : a.x.compareTo(b.x));
    final buffer = StringBuffer();
    _Placed? previous;
    for (final run in runs) {
      if (previous != null) {
        final gap = rtl
            ? previous.x - (run.x + run.width)
            : run.x - (previous.x + previous.width);
        final threshold = math.max(0.15 * run.size, 0.05 * medianSize);
        if (gap > 1.8 * math.max(run.size, previous.size) ||
            (buffer.length > 5 &&
                previous.size - run.size > 0.18 * previous.size)) {
          buffer.write('\t');
        } else if (gap > threshold && !buffer.toString().endsWith(' ')) {
          buffer.write(' ');
        }
      }
      buffer.write(run.text);
      previous = run;
    }
    return buffer.toString().replaceAll(RegExp(r' +'), ' ').trim();
  }

  static double _median(List<double> values) {
    final sorted = [...values]..sort();
    return sorted[sorted.length ~/ 2];
  }
}

/// A run after logical recovery, with its estimated width.
class _Placed {
  const _Placed(
    this.text,
    this.x,
    this.y,
    this.size,
    this.width,
    this.links,
    this.linkLabels,
    this.isBold,
  );
  final String text;
  final double x;
  final double y;
  final double size;
  final List<String> links;
  final bool isBold;
  final Map<String, String> linkLabels;
  final double width;
}

class _Line {
  _Line(this.y, this.size, this.runs);
  final double y;
  final double size;
  final List<_Placed> runs;

  _Placed get first => runs.first;
}

/// Small PDF tokenizer over a latin-1 decoded string.
class _Lexer {
  _Lexer(this._text);

  final String _text;
  int position = 0;

  bool get atEnd => position >= _text.length;

  /// Returns the next token: a num, [_PdfName], [_PdfBytes], [_PdfKeyword],
  /// or null at end of input.
  Object? next() {
    _skipSpace();
    if (atEnd) return null;
    final c = _text[position];
    if (c == '/') {
      final start = ++position;
      while (!atEnd && !_isDelimiter(_text[position])) {
        position++;
      }
      return _PdfName(_text.substring(start, position));
    }
    if (c == '(') return _literalString();
    if (c == '<') {
      if (position + 1 < _text.length && _text[position + 1] == '<') {
        position += 2;
        return const _PdfKeyword('<<');
      }
      final end = _text.indexOf('>', position);
      if (end < 0) {
        position = _text.length;
        return null;
      }
      final hex = _text
          .substring(position + 1, end)
          .replaceAll(RegExp(r'\s'), '');
      position = end + 1;
      return _PdfBytes(_hexBytes(hex));
    }
    if (c == '>' && position + 1 < _text.length && _text[position + 1] == '>') {
      position += 2;
      return const _PdfKeyword('>>');
    }
    if (c == '[' || c == ']' || c == '{' || c == '}' || c == ')' || c == '>') {
      position++;
      return _PdfKeyword(c);
    }
    if (RegExp(r'[0-9+\-.]').hasMatch(c)) {
      final start = position;
      position++;
      while (!atEnd && RegExp(r'[0-9.]').hasMatch(_text[position])) {
        position++;
      }
      final raw = _text.substring(start, position);
      if (raw.contains('.')) return double.tryParse(raw) ?? 0.0;
      return int.tryParse(raw) ?? 0;
    }
    final start = position;
    while (!atEnd && !_isDelimiter(_text[position])) {
      position++;
    }
    if (position == start) {
      position++;
      return const _PdfKeyword('');
    }
    return _PdfKeyword(_text.substring(start, position));
  }

  void _skipSpace() {
    while (!atEnd) {
      final c = _text[position];
      if (c == '%') {
        while (!atEnd && _text[position] != '\n' && _text[position] != '\r') {
          position++;
        }
      } else if (_isWhitespace(c)) {
        position++;
      } else {
        break;
      }
    }
  }

  _PdfBytes _literalString() {
    final out = <int>[];
    var depth = 0;
    position++;
    while (!atEnd) {
      final c = _text[position++];
      if (c == '(') {
        depth++;
        out.add(0x28);
      } else if (c == ')') {
        if (depth == 0) break;
        depth--;
        out.add(0x29);
      } else if (c == '\\' && !atEnd) {
        final e = _text[position++];
        switch (e) {
          case 'n':
            out.add(0x0A);
          case 'r':
            out.add(0x0D);
          case 't':
            out.add(0x09);
          case 'b':
            out.add(0x08);
          case 'f':
            out.add(0x0C);
          case '\n':
          case '\r':
            break;
          default:
            if (RegExp(r'[0-7]').hasMatch(e)) {
              var value = int.parse(e);
              for (
                var k = 0;
                k < 2 && !atEnd && RegExp(r'[0-7]').hasMatch(_text[position]);
                k++
              ) {
                value = value * 8 + int.parse(_text[position++]);
              }
              out.add(value & 0xFF);
            } else {
              out.add(e.codeUnitAt(0) & 0xFF);
            }
        }
      } else {
        out.add(c.codeUnitAt(0) & 0xFF);
      }
    }
    return _PdfBytes(Uint8List.fromList(out));
  }

  static Uint8List _hexBytes(String hex) {
    final clean = hex.length.isOdd ? '${hex}0' : hex;
    final out = Uint8List(clean.length ~/ 2);
    for (var i = 0; i < out.length; i++) {
      out[i] = int.parse(clean.substring(i * 2, i * 2 + 2), radix: 16);
    }
    return out;
  }

  static bool _isWhitespace(String c) =>
      c == ' ' ||
      c == '\n' ||
      c == '\r' ||
      c == '\t' ||
      c == '\f' ||
      c == '\x00';

  static bool _isDelimiter(String c) =>
      _isWhitespace(c) || '()<>[]{}/%'.contains(c);
}
