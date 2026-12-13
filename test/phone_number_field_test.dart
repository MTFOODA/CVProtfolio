import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cv_portfolio_maker/core/widgets/phone_number_field.dart';

void main() {
  testWidgets(
    'local phone passes validation and gains +20 when leaving the field',
    (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      final form = GlobalKey<FormState>();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Form(
              key: form,
              child: Column(
                children: [
                  PhoneNumberField(controller: controller),
                  const TextField(
                    decoration: InputDecoration(labelText: 'Next field'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      final phone = find.byType(TextFormField);
      await tester.enterText(phone, '01207910397');
      expect(form.currentState!.validate(), isTrue);
      await tester.pump();
      expect(
        controller.text,
        '01207910397',
        reason: 'Do not change the cursor while typing',
      );
      await tester.tap(find.widgetWithText(TextField, 'Next field'));
      await tester.pump();
      expect(controller.text, '+201207910397');
      expect(find.textContaining('Enter a valid phone number'), findsNothing);

      await tester.enterText(phone, '+44 20 7946 0000');
      expect(form.currentState!.validate(), isTrue);
      await tester.tap(find.widgetWithText(TextField, 'Next field'));
      await tester.pump();
      expect(controller.text, '+442079460000');

      await tester.enterText(phone, '01234');
      expect(form.currentState!.validate(), isFalse);
      await tester.tap(find.widgetWithText(TextField, 'Next field'));
      await tester.pump();
      expect(controller.text, '01234');
      expect(tester.takeException(), isNull);
    },
  );
}
