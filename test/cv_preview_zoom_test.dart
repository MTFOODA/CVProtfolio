import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cv_portfolio_maker/core/widgets/cv_preview_zoom.dart';

void main() {
  testWidgets(
    'mouse wheel scrolls normally and zooms only while Control is pressed',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              controller: scroll,
              child: Column(
                children: [
                  const SizedBox(height: 100),
                  const SizedBox(
                    height: 600,
                    child: CvPreviewZoom(
                      child: ColoredBox(
                        color: Colors.white,
                        child: SizedBox.expand(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 1200),
                ],
              ),
            ),
          ),
        ),
      );
      final point = tester.getCenter(find.byType(CvPreviewZoom));
      double scale() => tester
          .widgetList<Transform>(
            find.descendant(
              of: find.byType(InteractiveViewer),
              matching: find.byType(Transform),
            ),
          )
          .first
          .transform
          .getMaxScaleOnAxis();
      Future<void> wheel(double dy) async {
        await tester.sendEventToBinding(
          PointerScrollEvent(
            position: point,
            scrollDelta: Offset(0, dy),
            kind: PointerDeviceKind.mouse,
          ),
        );
        await tester.pump();
      }

      await wheel(100);
      expect(scale(), 1);
      expect(scroll.offset, greaterThan(0));
      final offset = scroll.offset;
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      await wheel(-100);
      final zoomed = scale();
      expect(zoomed, greaterThan(1));
      expect(scroll.offset, offset);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      await wheel(100);
      expect(scale(), zoomed);
      expect(scroll.offset, greaterThan(offset));
      expect(tester.takeException(), isNull);
      debugDefaultTargetPlatformOverride = null;
    },
  );
}
