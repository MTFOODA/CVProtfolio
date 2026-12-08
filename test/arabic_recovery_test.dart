import 'package:flutter_test/flutter_test.dart';

import 'package:cv_portfolio_maker/core/export/arabic_text.dart';
import 'package:cv_portfolio_maker/core/import/arabic_text_recovery.dart';

/// Visual order exactly as the app's exporter writes it into a PDF, recovered
/// back to logical order. This is the reverse direction of [prepareForPdf].
String _roundTrip(String logical) {
  final visual = prepareForPdf(logical, rtlBase: true);
  return recoverRunLogicalText(visual);
}

void main() {
  group('Arabic visual-to-logical recovery (app exporter round trip)', () {
    test('recovers an Arabic name exactly', () {
      expect(_roundTrip('أحمد بن علي'), 'أحمد بن علي');
    });

    test('recovers a job title exactly', () {
      expect(_roundTrip('مهندس برمجيات'), 'مهندس برمجيات');
    });

    test('keeps digits and punctuation in their logical place', () {
      expect(
        _roundTrip('الراتب المتوقع: 15000 دولار'),
        'الراتب المتوقع: 15000 دولار',
      );
    });

    test('recovers mirrored brackets in a parenthesised phrase', () {
      expect(
        _roundTrip('مطور تطبيقات الجوال (خبرة 8 سنوات)'),
        'مطور تطبيقات الجوال (خبرة 8 سنوات)',
      );
    });

    test('keeps an embedded e-mail address intact', () {
      expect(
        _roundTrip('البريد الإلكتروني: ahmed@example.com'),
        'البريد الإلكتروني: ahmed@example.com',
      );
    });

    test('keeps a phone number intact inside an Arabic line', () {
      expect(_roundTrip('الهاتف +20 123 456 7890'), 'الهاتف +20 123 456 7890');
    });
  });

  group('presentation glyph normalisation', () {
    test('maps Lam-Alef ligatures to their base letters', () {
      expect(normalizeArabicPresentation('\uFEFB'), '\u0644\u0627');
    });

    test('maps contextual letter forms to base letters', () {
      expect(normalizeArabicPresentation('\uFEAE\uFEDF'), '\u0631\u0644');
    });

    test('leaves base letters and Latin text unchanged', () {
      expect(normalizeArabicPresentation('abc \u0627'), 'abc \u0627');
    });
  });

  group('logical text runs', () {
    test('does not reorder runs that are already logical', () {
      expect(recoverRunLogicalText('أحمد بن علي'), 'أحمد بن علي');
    });

    test('detects right-to-left text by its majority script', () {
      expect(isRightToLeftText('مهندس Dart'), isTrue);
      expect(isRightToLeftText('Senior Engineer'), isFalse);
    });
  });
}
