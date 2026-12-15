import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../app/providers.dart';
import '../../core/ai/cv_ai_models.dart';
import '../../core/ai/job_match_models.dart';
import '../../core/domain/document_entity.dart';
import '../../core/domain/document_models.dart';
import '../../core/domain/enums.dart';
import '../../core/domain/profile_models.dart';
import '../../core/utils/profile_content.dart';
import '../../core/utils/utils.dart';

String jobMatchContentFingerprint(CvDocument document, UserProfile profile) =>
    sha256
        .convert(
          utf8.encode(
            jsonEncode({
              'profile': profile.toJson(),
              'included': document.includedProjectIds,
            }),
          ),
        )
        .toString();

/// Presentation changes only invalidate analysis when they change its content.
String jobMatchAnalysisFingerprint(CvDocument document, UserProfile profile) =>
    sha256
        .convert(utf8.encode(jsonEncode(jobMatchCvContext(document, profile))))
        .toString();

/// Re-read the selected CV before writing. Presentation-only changes made since
/// the proposal was generated are retained; content changes require a new edit.
Future<CvDocument> saveJobMatchProfile({
  required LocalBackendOrSupabase backend,
  required CvDocument expected,
  required UserProfile before,
  required UserProfile after,
  required bool Function() isActive,
  List<String>? Function()? includedOverride,
  List<SectionConfig>? Function(CvDocument current)? sectionsOverride,
}) async {
  void requireActive() {
    if (!isActive()) throw const CvAiFailure('account_changed');
  }

  requireActive();
  final owner = expected.ownerId;
  final current = await backend.loadDocument(expected.id, owner);
  requireActive();
  if (current == null ||
      current.ownerId != owner ||
      current.type != DocumentType.cv ||
      after.id != owner) {
    throw const CvAiFailure('cv_unavailable');
  }
  final profile = current.profileSnapshot ?? await backend.loadProfile(owner);
  requireActive();
  if (profile == null ||
      jobMatchContentFingerprint(current, profile) !=
          jobMatchContentFingerprint(expected, before)) {
    throw const CvAiFailure('cv_changed');
  }
  final draft = await backend.loadCvDraft(owner, current.id);
  requireActive();
  if (draft != null &&
      (draft.profileSyncPending ||
          draft.sectionTitles.isNotEmpty ||
          draft.removedSections.isNotEmpty ||
          jsonEncode(draft.profile.toJson()) != jsonEncode(before.toJson()))) {
    throw const CvAiFailure('draft_conflict');
  }
  final previousProjects = before.projects.map((entry) => entry.id).toSet();
  final nextProjects = after.projects.map((entry) => entry.id).toSet();
  final included = includedOverride != null
      ? includedOverride()
      : current.includedProjectIds == null
      ? null
      : <String>{
          ...current.includedProjectIds!.where(nextProjects.contains),
          ...nextProjects.difference(previousProjects),
        }.toList();
  var design = withProfileCustomSections(current.design, after);
  final oldCustom = {
    for (final section in before.customSections) section.id: section,
  };
  final nextCustom = {
    for (final section in after.customSections) section.id: section,
  };
  final oldJson = before.toJson();
  final newJson = after.toJson();
  const kinds = {
    'experiences': SectionKind.experience,
    'education': SectionKind.education,
    'projects': SectionKind.projects,
    'skills': SectionKind.skills,
    'languages': SectionKind.languages,
    'certificates': SectionKind.certificates,
    'courses': SectionKind.courses,
    'awards': SectionKind.awards,
    'volunteer': SectionKind.volunteer,
    'publications': SectionKind.publications,
    'references': SectionKind.references,
  };
  final newlyPopulated = <SectionKind>{
    for (final entry in kinds.entries)
      if ((oldJson[entry.key] as List).isEmpty &&
          (newJson[entry.key] as List).isNotEmpty)
        entry.value,
    if ((before.details.summary ?? '').trim().isEmpty &&
        (after.details.summary ?? '').trim().isNotEmpty)
      SectionKind.profile,
  };
  design = design.copyWith(
    sections: [
      for (final section in design.sections)
        if (!(oldCustom.containsKey(section.customSectionId) &&
            !nextCustom.containsKey(section.customSectionId)))
          section.customSectionId != null &&
                  oldCustom[section.customSectionId]?.title !=
                      nextCustom[section.customSectionId]?.title
              ? section.copyWith(
                  customTitle: () => nextCustom[section.customSectionId]?.title,
                )
              : section.customSectionId == null &&
                    newlyPopulated.contains(section.kind)
              ? section.copyWith(visible: true)
              : section,
      for (final kind in newlyPopulated)
        if (!design.sections.any(
          (section) => section.kind == kind && section.customSectionId == null,
        ))
          SectionConfig(id: newId(), kind: kind),
    ],
  );
  final restoredSections = sectionsOverride?.call(current);
  if (restoredSections != null) {
    design = design.copyWith(sections: restoredSections);
  }
  // A matching draft contains only an already saved copy. Remove it before
  // saving so an old builder draft cannot resurrect the pre-AI content.
  if (draft != null) {
    final latestDraft = await backend.loadCvDraft(owner, current.id);
    requireActive();
    if (latestDraft != null &&
        jsonEncode(latestDraft.toJson()) != jsonEncode(draft.toJson())) {
      throw const CvAiFailure('draft_conflict');
    }
    if (latestDraft != null) await backend.deleteCvDraft(owner, current.id);
    requireActive();
  }
  requireActive();
  final saved = await backend.saveDocument(
    current.copyWith(
      profileSnapshot: after,
      includedProjectIds: () => included,
      design: design,
      updatedAtIso: () => DateTime.now().toIso8601String(),
      version: current.version + 1,
    ),
  );
  requireActive();
  return saved;
}
