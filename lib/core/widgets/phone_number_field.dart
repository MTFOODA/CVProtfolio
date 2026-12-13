import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../utils/input_validation.dart';
import 'form_validation.dart';

/// Accepts local Egyptian mobiles and explicit international phone numbers.
class PhoneNumberField extends StatefulWidget {
  const PhoneNumberField({super.key, required this.controller});
  final TextEditingController controller;

  @override
  State<PhoneNumberField> createState() => _PhoneNumberFieldState();
}

class _PhoneNumberFieldState extends State<PhoneNumberField> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_focusChanged);
  }

  void _focusChanged() {
    if (!_focus.hasFocus) _normalize();
  }

  void _normalize() {
    final value = internationalPhone(widget.controller.text);
    if (value == null || value == widget.controller.text) return;
    widget.controller.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }

  @override
  void dispose() {
    _focus.removeListener(_focusChanged);
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: widget.controller,
    focusNode: _focus,
    validator: context.validatePhone,
    onFieldSubmitted: (_) => _normalize(),
    keyboardType: TextInputType.phone,
    textDirection: TextDirection.ltr,
    autofillHints: const [AutofillHints.telephoneNumber],
    decoration: InputDecoration(
      labelText: context.tr('phone'),
      hintText: '01234567890',
      helperText: context.tr('phoneCountryCodeHint'),
      helperMaxLines: 2,
    ),
  );
}
