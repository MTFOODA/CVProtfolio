/// Document and layout configuration models.
///
/// A [CvDocument] stores *configuration* (which sections appear, where, and how
/// they look). Content itself lives in [UserProfile], so several documents can
/// reuse the same profile with different presentation.
/// Hand-written document design + entity models (no code generation).
library;

import 'package:cv_portfolio_maker/core/domain/enum_converters.dart';
import 'package:cv_portfolio_maker/core/domain/enums.dart';

import 'portfolio_appearance.dart';

/// Per-section visibility and ordering configuration.
class SectionConfig {
  const SectionConfig({
    required this.id,
    this.kind = SectionKind.profile,
    this.customTitle,
    this.visible = true,
    this.slot = ColumnSlot.fullWidth,
    this.fieldVisibility = const <String, bool>{},
    this.hiddenEntryIds = const <String>[],
    this.entryOrder,
    this.pageBreakBefore = false,
    this.customSectionId,
  });

  final String id;
  final SectionKind kind;
  final String? customTitle;
  final bool visible;
  final ColumnSlot slot;
  final Map<String, bool> fieldVisibility;
  final List<String> hiddenEntryIds;
  final List<String>? entryOrder;
  final bool pageBreakBefore;
  final String? customSectionId;

  bool get isPageBreak => kind == SectionKind.pageBreak;

  String resolvedTitle(String Function(SectionKind) defaultTitle) {
    final custom = customTitle?.trim();
    return (custom == null || custom.isEmpty) ? defaultTitle(kind) : custom;
  }

  List<T> applyOrder<T>(List<T> items, String Function(T) idOf) {
    if (entryOrder == null || entryOrder!.isEmpty) return items;
    final byId = {for (final item in items) idOf(item): item};
    final ordered = <T>[];
    for (final id in entryOrder!) {
      final item = byId.remove(id);
      if (item != null) ordered.add(item);
    }
    ordered.addAll(byId.values);
    return ordered;
  }

  SectionConfig copyWith({
    String? id,
    SectionKind? kind,
    String? Function()? customTitle,
    bool? visible,
    ColumnSlot? slot,
    Map<String, bool>? fieldVisibility,
    List<String>? hiddenEntryIds,
    List<String>? Function()? entryOrder,
    bool? pageBreakBefore,
    String? Function()? customSectionId,
  }) => SectionConfig(
    id: id ?? this.id,
    kind: kind ?? this.kind,
    customTitle: customTitle == null ? this.customTitle : customTitle(),
    visible: visible ?? this.visible,
    slot: slot ?? this.slot,
    fieldVisibility: fieldVisibility ?? this.fieldVisibility,
    hiddenEntryIds: hiddenEntryIds ?? this.hiddenEntryIds,
    entryOrder: entryOrder == null ? this.entryOrder : entryOrder(),
    pageBreakBefore: pageBreakBefore ?? this.pageBreakBefore,
    customSectionId: customSectionId == null
        ? this.customSectionId
        : customSectionId(),
  );

  factory SectionConfig.fromJson(Map<String, dynamic> json) {
    final rawFields = json['fieldVisibility'];
    return SectionConfig(
      id: '${json['id'] ?? ''}',
      kind: SectionKindX.fromKey('${json['kind'] ?? 'profile'}'),
      customTitle: json['customTitle'] as String?,
      visible: json['visible'] as bool? ?? true,
      slot:
          ColumnSlot.values.asNameMap()['${json['slot']}'] ??
          ColumnSlot.fullWidth,
      fieldVisibility: rawFields is Map
          ? Map<String, bool>.from(
              rawFields.map((k, v) => MapEntry('$k', v == true)),
            )
          : const <String, bool>{},
      hiddenEntryIds: json['hiddenEntryIds'] is List
          ? List<String>.from((json['hiddenEntryIds'] as List).map((e) => '$e'))
          : const <String>[],
      entryOrder: json['entryOrder'] is List
          ? List<String>.from((json['entryOrder'] as List).map((e) => '$e'))
          : null,
      pageBreakBefore: json['pageBreakBefore'] as bool? ?? false,
      customSectionId: json['customSectionId'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind.key,
    'customTitle': customTitle,
    'visible': visible,
    'slot': slot.name,
    'fieldVisibility': fieldVisibility,
    'hiddenEntryIds': hiddenEntryIds,
    'entryOrder': entryOrder,
    'pageBreakBefore': pageBreakBefore,
    'customSectionId': customSectionId,
  };
}

/// Typography configuration shared by every rendering target.
class TypographyConfig {
  const TypographyConfig({
    this.headingFont = 'inter',
    this.bodyFont = 'inter',
    this.nameFont,
    this.professionalTitleFontSize,
    this.entryHeaderFontSize,
    this.dateFontSize,
    this.bodyFontSize = 10.5,
    this.headingFontSize = 18.0,
    this.sectionTitleFontSize = 14.0,
    this.headingScale = 1.0,
    this.bodyLineHeight = 1.35,
    this.headingLineHeight = 1.2,
    this.uppercaseSectionTitles = false,
    this.headingLetterSpacing = 0.2,
    this.nameItalic = false,
    this.professionalTitleItalic = false,
    this.sectionHeadingItalic = false,
    this.entryHeaderItalic = false,
    this.dateItalic = false,
  });

  final String headingFont;
  final String bodyFont;

  /// Null preserves legacy heading-font behavior; 'body' follows bodyFont.
  final String? nameFont;
  final double? professionalTitleFontSize;
  final double? entryHeaderFontSize;
  final double? dateFontSize;
  double get resolvedDateFontSize {
    final size = dateFontSize ?? bodyFontSize;
    return size.isFinite ? size.clamp(6, 24).toDouble() : 10.5;
  }

  String get resolvedNameFont =>
      nameFont == 'body' ? bodyFont : nameFont ?? headingFont;
  double get resolvedProfessionalTitleFontSize =>
      professionalTitleFontSize ?? bodyFontSize + 1;
  double get resolvedEntryHeaderFontSize => entryHeaderFontSize ?? bodyFontSize;
  final double bodyFontSize;
  final double headingFontSize;
  final double sectionTitleFontSize;
  final double headingScale;
  final double bodyLineHeight;
  final double headingLineHeight;
  final bool uppercaseSectionTitles;
  final double headingLetterSpacing;
  final bool nameItalic;
  final bool professionalTitleItalic;
  final bool sectionHeadingItalic;
  final bool entryHeaderItalic;
  final bool dateItalic;

  TypographyConfig copyWith({
    String? headingFont,
    String? bodyFont,
    String? nameFont,
    double? professionalTitleFontSize,
    double? entryHeaderFontSize,
    double? dateFontSize,
    double? bodyFontSize,
    double? headingFontSize,
    double? sectionTitleFontSize,
    double? headingScale,
    double? bodyLineHeight,
    double? headingLineHeight,
    bool? uppercaseSectionTitles,
    double? headingLetterSpacing,
    bool? nameItalic,
    bool? professionalTitleItalic,
    bool? sectionHeadingItalic,
    bool? entryHeaderItalic,
    bool? dateItalic,
  }) => TypographyConfig(
    headingFont: headingFont ?? this.headingFont,
    bodyFont: bodyFont ?? this.bodyFont,
    nameFont: nameFont ?? this.nameFont,
    professionalTitleFontSize:
        professionalTitleFontSize ?? this.professionalTitleFontSize,
    entryHeaderFontSize: entryHeaderFontSize ?? this.entryHeaderFontSize,
    dateFontSize: dateFontSize ?? this.dateFontSize,
    bodyFontSize: bodyFontSize ?? this.bodyFontSize,
    headingFontSize: headingFontSize ?? this.headingFontSize,
    sectionTitleFontSize: sectionTitleFontSize ?? this.sectionTitleFontSize,
    headingScale: headingScale ?? this.headingScale,
    bodyLineHeight: bodyLineHeight ?? this.bodyLineHeight,
    headingLineHeight: headingLineHeight ?? this.headingLineHeight,
    uppercaseSectionTitles:
        uppercaseSectionTitles ?? this.uppercaseSectionTitles,
    headingLetterSpacing: headingLetterSpacing ?? this.headingLetterSpacing,
    nameItalic: nameItalic ?? this.nameItalic,
    professionalTitleItalic:
        professionalTitleItalic ?? this.professionalTitleItalic,
    sectionHeadingItalic: sectionHeadingItalic ?? this.sectionHeadingItalic,
    entryHeaderItalic: entryHeaderItalic ?? this.entryHeaderItalic,
    dateItalic: dateItalic ?? this.dateItalic,
  );

  factory TypographyConfig.fromJson(
    Map<String, dynamic> json,
  ) => TypographyConfig(
    headingFont: '${json['headingFont'] ?? 'inter'}',
    bodyFont: '${json['bodyFont'] ?? 'inter'}',
    nameFont: json['nameFont'] as String?,
    professionalTitleFontSize: (json['professionalTitleFontSize'] as num?)
        ?.toDouble(),
    entryHeaderFontSize: (json['entryHeaderFontSize'] as num?)?.toDouble(),
    dateFontSize: (json['dateFontSize'] as num?)?.toDouble(),
    bodyFontSize: (json['bodyFontSize'] as num?)?.toDouble() ?? 10.5,
    headingFontSize: (json['headingFontSize'] as num?)?.toDouble() ?? 18.0,
    sectionTitleFontSize:
        (json['sectionTitleFontSize'] as num?)?.toDouble() ?? 14.0,
    headingScale: (json['headingScale'] as num?)?.toDouble() ?? 1.0,
    bodyLineHeight: (json['bodyLineHeight'] as num?)?.toDouble() ?? 1.35,
    headingLineHeight: (json['headingLineHeight'] as num?)?.toDouble() ?? 1.2,
    uppercaseSectionTitles: json['uppercaseSectionTitles'] as bool? ?? false,
    headingLetterSpacing:
        (json['headingLetterSpacing'] as num?)?.toDouble() ?? 0.2,
    nameItalic: json['nameItalic'] as bool? ?? false,
    professionalTitleItalic: json['professionalTitleItalic'] as bool? ?? false,
    sectionHeadingItalic: json['sectionHeadingItalic'] as bool? ?? false,
    entryHeaderItalic: json['entryHeaderItalic'] as bool? ?? false,
    dateItalic: json['dateItalic'] as bool? ?? false,
  );

  Map<String, dynamic> toJson() => {
    'headingFont': headingFont,
    'bodyFont': bodyFont,
    'nameFont': nameFont,
    'professionalTitleFontSize': professionalTitleFontSize,
    'entryHeaderFontSize': entryHeaderFontSize,
    'dateFontSize': dateFontSize,
    'bodyFontSize': bodyFontSize,
    'headingFontSize': headingFontSize,
    'sectionTitleFontSize': sectionTitleFontSize,
    'headingScale': headingScale,
    'bodyLineHeight': bodyLineHeight,
    'headingLineHeight': headingLineHeight,
    'uppercaseSectionTitles': uppercaseSectionTitles,
    'headingLetterSpacing': headingLetterSpacing,
    'nameItalic': nameItalic,
    'professionalTitleItalic': professionalTitleItalic,
    'sectionHeadingItalic': sectionHeadingItalic,
    'entryHeaderItalic': entryHeaderItalic,
    'dateItalic': dateItalic,
  };
}

/// Colour palette for a document, stored as ARGB integers.
class ColorConfig {
  const ColorConfig({
    this.primary = 0xFF1F2933,
    this.secondary = 0xFF52606D,
    this.accent = 0xFF2563EB,
    this.paper = 0xFFFFFFFF,
    this.background = 0xFFFFFFFF,
    // Headings (the name, section titles) default to the body colour: nothing
    // in the renderers paints a dark band behind them, so a white default would
    // make the name invisible on the default white paper.
    this.headingText = 0xFF1F2933,
    this.bodyText = 0xFF1F2933,
    this.divider = 0xFFCBD2D9,
  });

  final int primary;
  final int secondary;
  final int accent;
  final int paper;
  final int background;
  final int headingText;
  final int bodyText;
  final int divider;

  ColorConfig copyWith({
    int? primary,
    int? secondary,
    int? accent,
    int? paper,
    int? background,
    int? headingText,
    int? bodyText,
    int? divider,
  }) => ColorConfig(
    primary: primary ?? this.primary,
    secondary: secondary ?? this.secondary,
    accent: accent ?? this.accent,
    paper: paper ?? this.paper,
    background: background ?? this.background,
    headingText: headingText ?? this.headingText,
    bodyText: bodyText ?? this.bodyText,
    divider: divider ?? this.divider,
  );

  factory ColorConfig.fromJson(Map<String, dynamic> json) => ColorConfig(
    primary: (json['primary'] as num?)?.toInt() ?? 0xFF1F2933,
    secondary: (json['secondary'] as num?)?.toInt() ?? 0xFF52606D,
    accent: (json['accent'] as num?)?.toInt() ?? 0xFF2563EB,
    paper: (json['paper'] as num?)?.toInt() ?? 0xFFFFFFFF,
    background: (json['background'] as num?)?.toInt() ?? 0xFFFFFFFF,
    headingText: (json['headingText'] as num?)?.toInt() ?? 0xFF1F2933,
    bodyText: (json['bodyText'] as num?)?.toInt() ?? 0xFF1F2933,
    divider: (json['divider'] as num?)?.toInt() ?? 0xFFCBD2D9,
  );

  Map<String, dynamic> toJson() => {
    'primary': primary,
    'secondary': secondary,
    'accent': accent,
    'paper': paper,
    'background': background,
    'headingText': headingText,
    'bodyText': bodyText,
    'divider': divider,
  };
}

/// Spacing, margins and geometry.
class SpacingConfig {
  const SpacingConfig({
    this.pageMargin = 40.0,
    this.horizontalMargin,
    this.verticalMargin,
    this.pagePadding = 0.0,
    this.sectionSpacing = 16.0,
    this.itemSpacing = 8.0,
    this.paragraphSpacing = 6.0,
    this.columnGap = 16.0,
    this.leftColumnRatio = 0.38,
    this.isRtl = false,
  });

  /// Extra inner padding for the document surface.
  final double pageMargin;

  /// Points, independently adjustable; null preserves legacy pageMargin.
  final double? horizontalMargin;
  final double? verticalMargin;
  double get resolvedHorizontalMargin =>
      (horizontalMargin ?? pageMargin) + pagePadding;
  double get resolvedVerticalMargin =>
      (verticalMargin ?? pageMargin) + pagePadding;
  final double pagePadding;
  final double sectionSpacing;
  final double itemSpacing;
  final double paragraphSpacing;
  final double columnGap;

  /// Relative width of the left column (0.2 - 0.8).
  final double leftColumnRatio;

  /// Renders the document right-to-left.
  final bool isRtl;

  SpacingConfig copyWith({
    double? pageMargin,
    double? horizontalMargin,
    double? verticalMargin,
    double? pagePadding,
    double? sectionSpacing,
    double? itemSpacing,
    double? paragraphSpacing,
    double? columnGap,
    double? leftColumnRatio,
    bool? isRtl,
  }) => SpacingConfig(
    pageMargin: pageMargin ?? this.pageMargin,
    horizontalMargin: horizontalMargin ?? this.horizontalMargin,
    verticalMargin: verticalMargin ?? this.verticalMargin,
    pagePadding: pagePadding ?? this.pagePadding,
    sectionSpacing: sectionSpacing ?? this.sectionSpacing,
    itemSpacing: itemSpacing ?? this.itemSpacing,
    paragraphSpacing: paragraphSpacing ?? this.paragraphSpacing,
    columnGap: columnGap ?? this.columnGap,
    leftColumnRatio: leftColumnRatio ?? this.leftColumnRatio,
    isRtl: isRtl ?? this.isRtl,
  );

  factory SpacingConfig.fromJson(Map<String, dynamic> json) => SpacingConfig(
    pageMargin: (json['pageMargin'] as num?)?.toDouble() ?? 40.0,
    horizontalMargin: (json['horizontalMargin'] as num?)?.toDouble(),
    verticalMargin: (json['verticalMargin'] as num?)?.toDouble(),
    pagePadding: (json['pagePadding'] as num?)?.toDouble() ?? 0.0,
    sectionSpacing: (json['sectionSpacing'] as num?)?.toDouble() ?? 16.0,
    itemSpacing: (json['itemSpacing'] as num?)?.toDouble() ?? 8.0,
    paragraphSpacing: (json['paragraphSpacing'] as num?)?.toDouble() ?? 6.0,
    columnGap: (json['columnGap'] as num?)?.toDouble() ?? 16.0,
    leftColumnRatio: (json['leftColumnRatio'] as num?)?.toDouble() ?? 0.38,
    isRtl: json['isRtl'] as bool? ?? false,
  );

  Map<String, dynamic> toJson() => {
    'pageMargin': pageMargin,
    'horizontalMargin': horizontalMargin,
    'verticalMargin': verticalMargin,
    'pagePadding': pagePadding,
    'sectionSpacing': sectionSpacing,
    'itemSpacing': itemSpacing,
    'paragraphSpacing': paragraphSpacing,
    'columnGap': columnGap,
    'leftColumnRatio': leftColumnRatio,
    'isRtl': isRtl,
  };
}

/// Page geometry and header/footer behaviour.
class PageConfig {
  const PageConfig({
    this.pageSize = 'a4',
    this.portrait = true,
    this.showPageNumbers = true,
    this.showHeader = false,
    this.headerText,
    this.showFooter = false,
    this.footerText,
  });

  /// Page size key: `a4`, `letter` or `legal`.
  final String pageSize;
  final bool portrait;
  final bool showPageNumbers;
  final bool showHeader;
  final String? headerText;
  final bool showFooter;
  final String? footerText;

  PageConfig copyWith({
    String? pageSize,
    bool? portrait,
    bool? showPageNumbers,
    bool? showHeader,
    String? headerText,
    bool? showFooter,
    String? footerText,
  }) => PageConfig(
    pageSize: pageSize ?? this.pageSize,
    portrait: portrait ?? this.portrait,
    showPageNumbers: showPageNumbers ?? this.showPageNumbers,
    showHeader: showHeader ?? this.showHeader,
    headerText: headerText ?? this.headerText,
    showFooter: showFooter ?? this.showFooter,
    footerText: footerText ?? this.footerText,
  );

  factory PageConfig.fromJson(Map<String, dynamic> json) => PageConfig(
    pageSize: '${json['pageSize'] ?? 'a4'}',
    portrait: json['portrait'] as bool? ?? true,
    showPageNumbers: json['showPageNumbers'] as bool? ?? true,
    showHeader: json['showHeader'] as bool? ?? false,
    headerText: json['headerText'] as String?,
    showFooter: json['showFooter'] as bool? ?? false,
    footerText: json['footerText'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'pageSize': pageSize,
    'portrait': portrait,
    'showPageNumbers': showPageNumbers,
    'showHeader': showHeader,
    'headerText': headerText,
    'showFooter': showFooter,
    'footerText': footerText,
  };
}

/// Visual presentation options.
class PresentationConfig {
  const PresentationConfig({
    this.dividerStyle = DividerStyle.thin,
    this.avatarShape = AvatarShape.circle,
    this.avatarSize = 72.0,
    this.showContactIcons = true,
    this.contactInline = false,
    this.showSectionIcons = true,
    this.showEntryLinkIcons = true,
    this.headerStyle = 'split',
    this.contactArrangement,
    this.contactIconStyle = 'plain',
    this.contactIconSize,
    this.showContactLabels = false,
    this.identityArrangement = 'stacked',
    this.dateLocationPosition = 'belowTitle',
    this.organizationPosition = 'belowTitle',
    this.projectCardStyle = 'card',
    this.projectImageAspectRatio = 1.6,
    this.showProjectTechChips = true,
    String skillsStyle = 'columns',
    this.skillsColumns = 2,
    this.languagesColumns = 2,
    this.skillGroups = const {},
  }) : skillsStyle = skillsStyle == 'grouped' || skillsStyle == 'comma'
           ? skillsStyle
           : 'columns';

  final DividerStyle dividerStyle;
  final AvatarShape avatarShape;

  /// Avatar diameter in points.
  final double avatarSize;
  final bool showContactIcons;

  /// `true` stacks contact details, `false` separates with bullets.
  final bool contactInline;
  final bool showSectionIcons;
  final bool showEntryLinkIcons;

  /// Header style: `left`, `center` or `split`.
  final String headerStyle;
  final String? contactArrangement;
  String get resolvedContactArrangement =>
      contactArrangement ?? (contactInline ? 'compact' : 'multiRow');
  final String contactIconStyle;
  final double? contactIconSize;
  final bool showContactLabels;
  final String identityArrangement;

  double resolvedContactIconSize(double bodySize) {
    final value = contactIconSize ?? bodySize;
    return value.isFinite ? value.clamp(8, 24).toDouble() : 12;
  }

  final String dateLocationPosition;
  final String organizationPosition;

  /// Portfolio project card style: `card`, `flat` or `gallery`.
  final String projectCardStyle;

  /// Aspect ratio (width / height) for project cover images.
  final double projectImageAspectRatio;
  final bool showProjectTechChips;

  /// CV-only skills presentation. Group assignments override profile categories.
  final String skillsStyle;
  final int skillsColumns;
  final int languagesColumns;
  final Map<String, String> skillGroups;

  PresentationConfig copyWith({
    DividerStyle? dividerStyle,
    AvatarShape? avatarShape,
    double? avatarSize,
    bool? showContactIcons,
    bool? contactInline,
    bool? showSectionIcons,
    bool? showEntryLinkIcons,
    String? headerStyle,
    String? contactArrangement,
    String? contactIconStyle,
    double? contactIconSize,
    bool? showContactLabels,
    String? identityArrangement,
    String? dateLocationPosition,
    String? organizationPosition,
    String? projectCardStyle,
    double? projectImageAspectRatio,
    bool? showProjectTechChips,
    String? skillsStyle,
    int? skillsColumns,
    int? languagesColumns,
    Map<String, String>? skillGroups,
  }) => PresentationConfig(
    dividerStyle: dividerStyle ?? this.dividerStyle,
    avatarShape: avatarShape ?? this.avatarShape,
    avatarSize: avatarSize ?? this.avatarSize,
    showContactIcons: showContactIcons ?? this.showContactIcons,
    contactInline: contactInline ?? this.contactInline,
    showSectionIcons: showSectionIcons ?? this.showSectionIcons,
    showEntryLinkIcons: showEntryLinkIcons ?? this.showEntryLinkIcons,
    headerStyle: headerStyle ?? this.headerStyle,
    contactArrangement: contactArrangement ?? this.contactArrangement,
    contactIconStyle: contactIconStyle ?? this.contactIconStyle,
    contactIconSize: contactIconSize ?? this.contactIconSize,
    showContactLabels: showContactLabels ?? this.showContactLabels,
    identityArrangement: identityArrangement ?? this.identityArrangement,
    dateLocationPosition: dateLocationPosition ?? this.dateLocationPosition,
    organizationPosition: organizationPosition ?? this.organizationPosition,
    projectCardStyle: projectCardStyle ?? this.projectCardStyle,
    projectImageAspectRatio:
        projectImageAspectRatio ?? this.projectImageAspectRatio,
    showProjectTechChips: showProjectTechChips ?? this.showProjectTechChips,
    skillsStyle: skillsStyle ?? this.skillsStyle,
    skillsColumns: skillsColumns ?? this.skillsColumns,
    languagesColumns: languagesColumns ?? this.languagesColumns,
    skillGroups: skillGroups ?? this.skillGroups,
  );

  factory PresentationConfig.fromJson(
    Map<String, dynamic> json,
  ) => PresentationConfig(
    dividerStyle: const DividerStyleConverter().fromJson(json['dividerStyle']),
    avatarShape: const AvatarShapeConverter().fromJson(json['avatarShape']),
    avatarSize: (json['avatarSize'] as num?)?.toDouble() ?? 72.0,
    showContactIcons: json['showContactIcons'] as bool? ?? true,
    contactInline: json['contactInline'] as bool? ?? false,
    showSectionIcons: json['showSectionIcons'] as bool? ?? true,
    showEntryLinkIcons: json['showEntryLinkIcons'] as bool? ?? true,
    headerStyle: '${json['headerStyle'] ?? 'split'}',
    contactArrangement: json['contactArrangement'] as String?,
    contactIconStyle: '${json['contactIconStyle'] ?? 'plain'}',
    contactIconSize: (json['contactIconSize'] as num?)?.toDouble(),
    showContactLabels: json['showContactLabels'] as bool? ?? false,
    identityArrangement: '${json['identityArrangement'] ?? 'stacked'}',
    dateLocationPosition: '${json['dateLocationPosition'] ?? 'belowTitle'}',
    organizationPosition: '${json['organizationPosition'] ?? 'belowTitle'}',
    projectCardStyle: '${json['projectCardStyle'] ?? 'card'}',
    projectImageAspectRatio:
        (json['projectImageAspectRatio'] as num?)?.toDouble() ?? 1.6,
    showProjectTechChips: json['showProjectTechChips'] as bool? ?? true,
    skillsStyle: json['skillsStyle'] is String
        ? json['skillsStyle'] as String
        : 'columns',
    languagesColumns:
        (json['languagesColumns'] as num?)?.toInt().clamp(2, 3) ?? 2,
    skillsColumns:
        ((json['skillsColumns'] as num? ?? json['skillsRows'] as num?)
                    ?.toInt() ??
                2)
            .clamp(2, 3),
    skillGroups: json['skillGroups'] is Map
        ? {
            for (final entry in (json['skillGroups'] as Map).entries)
              if (entry.value is String) '${entry.key}': entry.value as String,
          }
        : const {},
  );

  Map<String, dynamic> toJson() => {
    'dividerStyle': const DividerStyleConverter().toJson(dividerStyle),
    'avatarShape': const AvatarShapeConverter().toJson(avatarShape),
    'avatarSize': avatarSize,
    'showContactIcons': showContactIcons,
    'contactInline': contactInline,
    'showSectionIcons': showSectionIcons,
    'showEntryLinkIcons': showEntryLinkIcons,
    'headerStyle': headerStyle,
    'contactArrangement': contactArrangement,
    'contactIconStyle': contactIconStyle,
    'contactIconSize': contactIconSize,
    'showContactLabels': showContactLabels,
    'identityArrangement': identityArrangement,
    'dateLocationPosition': dateLocationPosition,
    'organizationPosition': organizationPosition,
    'projectCardStyle': projectCardStyle,
    'projectImageAspectRatio': projectImageAspectRatio,
    'showProjectTechChips': showProjectTechChips,
    'skillsStyle': skillsStyle,
    'skillsColumns': skillsColumns,
    'languagesColumns': languagesColumns,
    'skillGroups': skillGroups,
  };
}

/// A portfolio-only portrait; never part of the CV profile snapshot.
class PortfolioAvatarConfig {
  const PortfolioAvatarConfig({this.path, this.visible = true, this.size = 88});
  final String? path;
  final bool visible;
  final double size;
  double get resolvedSize => size.isFinite ? size.clamp(64, 144) : 88;
  String? source(String? legacyAvatar) => visible ? path ?? legacyAvatar : null;
  PortfolioAvatarConfig copyWith({
    String? Function()? path,
    bool? visible,
    double? size,
  }) => PortfolioAvatarConfig(
    path: path == null ? this.path : path(),
    visible: visible ?? this.visible,
    size: size ?? this.size,
  );
  factory PortfolioAvatarConfig.fromJson(Map<String, dynamic> json) =>
      PortfolioAvatarConfig(
        path: json['path'] as String?,
        visible: json['visible'] as bool? ?? true,
        size: (json['size'] as num?)?.toDouble() ?? 88,
      );
  Map<String, dynamic> toJson() => {
    'path': path,
    'visible': visible,
    'size': resolvedSize,
  };
}

/// The complete design configuration shared by previews and exporters.
class DocumentDesign {
  const DocumentDesign({
    this.layoutMode = LayoutMode.one,
    this.typography = const TypographyConfig(),
    this.colors = const ColorConfig(),
    this.spacing = const SpacingConfig(),
    this.page = const PageConfig(),
    this.presentation = const PresentationConfig(),
    this.sections = const <SectionConfig>[],
    this.templateId = 'minimal',
    this.isRtl = false,
    this.sourceCvId,
    this.portfolioAvatar = const PortfolioAvatarConfig(),
    this.portfolioAppearance = const PortfolioAppearance(),
  });

  final LayoutMode layoutMode;
  final TypographyConfig typography;
  final ColorConfig colors;
  final SpacingConfig spacing;
  final PageConfig page;
  final PresentationConfig presentation;
  final List<SectionConfig> sections;

  /// Template this design originated from, for "reset to template".
  final String templateId;
  final bool isRtl;

  /// CV whose saved content supplies this portfolio.
  final String? sourceCvId;

  /// Stored separately from CV content and ignored by CV renderers/exporters.
  final PortfolioAvatarConfig portfolioAvatar;
  final PortfolioAppearance portfolioAppearance;

  DocumentDesign copyWith({
    LayoutMode? layoutMode,
    TypographyConfig? typography,
    ColorConfig? colors,
    SpacingConfig? spacing,
    PageConfig? page,
    PresentationConfig? presentation,
    List<SectionConfig>? sections,
    String? templateId,
    bool? isRtl,
    String? sourceCvId,
    PortfolioAvatarConfig? portfolioAvatar,
    PortfolioAppearance? portfolioAppearance,
  }) => DocumentDesign(
    layoutMode: layoutMode ?? this.layoutMode,
    typography: typography ?? this.typography,
    colors: colors ?? this.colors,
    spacing: spacing ?? this.spacing,
    page: page ?? this.page,
    presentation: presentation ?? this.presentation,
    sections: sections ?? this.sections,
    templateId: templateId ?? this.templateId,
    isRtl: isRtl ?? this.isRtl,
    sourceCvId: sourceCvId ?? this.sourceCvId,
    portfolioAvatar: portfolioAvatar ?? this.portfolioAvatar,
    portfolioAppearance: portfolioAppearance ?? this.portfolioAppearance,
  );

  factory DocumentDesign.fromJson(Map<String, dynamic> json) {
    List<SectionConfig> sectionsOf(dynamic raw) {
      if (raw is! List) return const <SectionConfig>[];
      return raw
          .whereType<Map>()
          .map((e) => SectionConfig.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }

    T nested<T>(
      dynamic raw,
      T Function(Map<String, dynamic>) decode,
      T fallback,
    ) => raw is Map ? decode(Map<String, dynamic>.from(raw)) : fallback;

    return DocumentDesign(
      layoutMode: const LayoutModeConverter().fromJson(json['layoutMode']),
      typography: nested(
        json['typography'],
        TypographyConfig.fromJson,
        const TypographyConfig(),
      ),
      colors: nested(json['colors'], ColorConfig.fromJson, const ColorConfig()),
      spacing: nested(
        json['spacing'],
        SpacingConfig.fromJson,
        const SpacingConfig(),
      ),
      page: nested(json['page'], PageConfig.fromJson, const PageConfig()),
      presentation: nested(
        json['presentation'],
        PresentationConfig.fromJson,
        const PresentationConfig(),
      ),
      sections: sectionsOf(json['sections']),
      templateId: '${json['templateId'] ?? 'minimal'}',
      isRtl: json['isRtl'] as bool? ?? false,
      sourceCvId: json['sourceCvId'] as String?,
      portfolioAvatar: nested(
        json['portfolioAvatar'],
        PortfolioAvatarConfig.fromJson,
        const PortfolioAvatarConfig(),
      ),
      portfolioAppearance: nested(
        json['portfolioAppearance'],
        PortfolioAppearance.fromJson,
        const PortfolioAppearance(),
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'layoutMode': const LayoutModeConverter().toJson(layoutMode),
    'typography': typography.toJson(),
    'colors': colors.toJson(),
    'spacing': spacing.toJson(),
    'page': page.toJson(),
    'presentation': presentation.toJson(),
    'sections': sections.map((s) => s.toJson()).toList(),
    'templateId': templateId,
    'isRtl': isRtl,
    if (sourceCvId != null) 'sourceCvId': sourceCvId,
    'portfolioAvatar': portfolioAvatar.toJson(),
    'portfolioAppearance': portfolioAppearance.toJson(),
  };
}

/// Extension helpers for [DocumentDesign].
extension DocumentDesignX on DocumentDesign {
  /// Visible sections in stored order (page breaks included).
  List<SectionConfig> get visibleSections =>
      sections.where((s) => s.visible).toList();

  /// Sections assigned to the full width.
  List<SectionConfig> get fullWidthSections =>
      visibleSections.where((s) => s.slot == ColumnSlot.fullWidth).toList();

  /// Sections assigned to the left column.
  List<SectionConfig> get leftSections =>
      visibleSections.where((s) => s.slot == ColumnSlot.left).toList();

  /// Sections assigned to the right column.
  List<SectionConfig> get rightSections =>
      visibleSections.where((s) => s.slot == ColumnSlot.right).toList();

  /// Full-width sections in their saved order, preserving every other setting.
  DocumentDesign asSingleColumn() {
    if (layoutMode == LayoutMode.one &&
        sections.every((s) => s.slot == ColumnSlot.fullWidth)) {
      return this;
    }
    return copyWith(
      layoutMode: LayoutMode.one,
      sections: [
        for (final section in sections)
          section.copyWith(slot: ColumnSlot.fullWidth),
      ],
    );
  }

  /// `true` when the layout uses two columns.
  bool get usesTwoColumns =>
      layoutMode == LayoutMode.two || layoutMode == LayoutMode.mix;

  /// Looks up a section by kind.
  SectionConfig? sectionOf(SectionKind kind) {
    for (final section in sections) {
      if (section.kind == kind) return section;
    }
    return null;
  }
}
