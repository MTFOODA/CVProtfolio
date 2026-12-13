import 'package:flutter/material.dart';

import '../../core/domain/document_models.dart';
import '../../core/l10n/app_strings.dart';
import 'design_controls.dart';

class LanguageLayoutControls extends StatelessWidget {
  const LanguageLayoutControls({
    super.key,
    required this.design,
    required this.onChanged,
  });
  final DocumentDesign design;
  final ValueChanged<DocumentDesign> onChanged;

  @override
  Widget build(BuildContext context) => DesignCard(
    title: context.tr('languagesDisplay'),
    children: [
      DesignLabel(context.tr('skillsColumnCount')),
      DesignChoices<int>(
        value: design.presentation.languagesColumns.clamp(2, 3),
        options: {
          2: context.tr('skillsTwoColumns'),
          3: context.tr('skillsThreeColumns'),
        },
        onChanged: (value) => onChanged(
          design.copyWith(
            presentation: design.presentation.copyWith(languagesColumns: value),
          ),
        ),
      ),
    ],
  );
}
