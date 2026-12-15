/// "Import existing CV": pick a file, extract and classify it in the
/// background, then open the CV wizard with the extracted
/// content as a draft. Nothing is written to the CV or the profile until the
/// user saves in the wizard.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:cv_portfolio_maker/app/providers.dart';
import 'package:cv_portfolio_maker/app/biometric_lock.dart';
import 'package:cv_portfolio_maker/core/import/cv_import_mapper.dart';
import 'package:cv_portfolio_maker/core/import/cv_text_parser.dart';
import 'package:cv_portfolio_maker/core/import/import_models.dart';
import 'package:cv_portfolio_maker/core/import/import_source.dart';
import 'package:cv_portfolio_maker/core/l10n/app_strings.dart';
import 'package:cv_portfolio_maker/data/repositories.dart';

const _importExtensions = ['pdf', 'docx', 'txt', 'png', 'jpg', 'jpeg'];

/// Runs the whole import. Returns when the user has opened the wizard, or
/// when the import was cancelled or failed (a message is shown in that case).
Future<void> runCvImport(
  BuildContext context,
  WidgetRef ref,
  String userId, {
  VoidCallback? onWizardClosed,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  final themes = InheritedTheme.capture(from: context, to: navigator.context);
  final notesTitle = context.tr('importNotesSection');
  final genericError = context.tr('importErrorGeneric');
  final failureTexts = {
    for (final reason in ImportFailureReason.values)
      reason: context.tr(_failureKey(reason)),
  };

  final PlatformFile? picked;
  try {
    picked = await ref
        .read(biometricLockProvider.notifier)
        .runExternalActivity(
          () => FilePicker.pickFile(
            type: FileType.custom,
            allowedExtensions: _importExtensions,
          ),
        );
  } catch (_) {
    if (context.mounted && messenger.mounted) {
      messenger.showSnackBar(SnackBar(content: Text(genericError)));
    }
    return;
  }
  if (picked == null || !context.mounted) return;
  final file = picked;

  final stage = ValueNotifier<int>(0);
  var cancelled = false;
  var progressOpen = true;
  late final DialogRoute<void> progressRoute;
  void closeProgress() {
    if (progressOpen) {
      progressOpen = false;
      if (progressRoute.isActive) navigator.removeRoute(progressRoute);
    }
  }

  progressRoute = DialogRoute<void>(
    context: context,
    themes: themes,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: _ImportProgressDialog(
        stage: stage,
        onCancel: () {
          cancelled = true;
          closeProgress();
        },
      ),
    ),
  );
  unawaited(
    navigator.push(progressRoute).then((_) {
      if (progressOpen) {
        progressOpen = false;
        cancelled = true;
      }
    }),
  );

  try {
    stage.value = 0;
    await Future<void>.delayed(Duration.zero);
    final bytes = await _readPicked(file);
    if (cancelled || !context.mounted) return;

    stage.value = 1;
    await Future<void>.delayed(Duration.zero);
    final extraction = await compute(
      _extractForImport,
      _ImportInput(file.name, bytes),
    );
    if (cancelled || !context.mounted) return;
    final document = extraction.document;
    if (document == null) {
      throw ImportFailure(ImportFailureReason.values[extraction.reasonIndex!]);
    }

    stage.value = 2;
    await Future<void>.delayed(Duration.zero);
    final parsed = await compute(_classifyForImport, document);
    if (cancelled || !context.mounted) return;

    stage.value = 3;
    final backend = ref.read(backendProvider);
    final draft = buildNewCvImportDraft(
      parsed,
      userId: userId,
      notesSectionTitle: notesTitle,
    );

    stage.value = 4;
    await Future<void>.delayed(Duration.zero);
    if (cancelled || !context.mounted) return;
    closeProgress();
    if (!context.mounted) return;

    final existingDraft = await backend.loadCvDraft(userId, importDraftKey);
    if (!context.mounted) return;
    if (existingDraft != null) {
      final replace = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: Text(context.tr('importReplaceDraftTitle')),
          content: Text(context.tr('importReplaceDraftBody')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(context.tr('importCancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(context.tr('importReplaceConfirm')),
            ),
          ],
        ),
      );
      if (replace != true || !context.mounted) return;
    }

    await backend.saveCvDraft(
      userId,
      importDraftKey,
      CvBuilderDraft(profile: draft),
    );
    if (context.mounted) ref.invalidate(importDraftProvider(userId));
    if (context.mounted) {
      unawaited(
        context
            .push<void>('/wizard/import')
            .then((_) => onWizardClosed?.call()),
      );
      if (parsed.warnings.isNotEmpty) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              parsed.warnings
                  .map((warning) => context.tr(_warningKey(warning)))
                  .join('\n'),
            ),
            duration: const Duration(seconds: 8),
          ),
        );
      }
    }
  } on ImportFailure catch (failure) {
    closeProgress();
    if (cancelled || !context.mounted || !messenger.mounted) return;
    messenger.showSnackBar(
      SnackBar(content: Text(failureTexts[failure.reason]!)),
    );
  } catch (_) {
    closeProgress();
    if (cancelled || !context.mounted || !messenger.mounted) return;
    messenger.showSnackBar(SnackBar(content: Text(genericError)));
  } finally {
    closeProgress();
    unawaited(progressRoute.completed.then((_) => stage.dispose()));
  }
}

Future<Uint8List> _readPicked(PlatformFile file) async {
  if ((file.lengthSync() ?? 0) > maxImportFileBytes) {
    throw const ImportFailure(ImportFailureReason.tooLarge);
  }
  final buffer = BytesBuilder(copy: false);
  await for (final chunk in file.readAsByteStream()) {
    buffer.add(chunk);
    if (buffer.length > maxImportFileBytes) {
      throw const ImportFailure(ImportFailureReason.tooLarge);
    }
  }
  return buffer.takeBytes();
}

String _failureKey(ImportFailureReason reason) => switch (reason) {
  ImportFailureReason.unsupportedFormat => 'importErrorUnsupported',
  ImportFailureReason.imageOcrUnsupported => 'importErrorOcr',
  ImportFailureReason.tooLarge => 'importErrorTooLarge',
  ImportFailureReason.empty => 'importErrorEmpty',
  ImportFailureReason.corrupted => 'importErrorCorrupted',
  ImportFailureReason.encrypted => 'importErrorEncrypted',
  ImportFailureReason.noExtractableText => 'importErrorNoText',
  ImportFailureReason.tooComplex => 'importErrorTooComplex',
};

/// Message sent to the background isolate. Plain data only.
class _ImportInput {
  const _ImportInput(this.fileName, this.bytes);
  final String fileName;
  final Uint8List bytes;
}

/// Result of extraction. Exactly one of [document] and [reasonIndex] is set.
class _Extraction {
  const _Extraction.success(this.document) : reasonIndex = null;
  const _Extraction.failure(this.reasonIndex) : document = null;
  final ExtractedDocument? document;
  final int? reasonIndex;
}

_Extraction _extractForImport(_ImportInput input) {
  try {
    return _Extraction.success(readImportDocument(input.fileName, input.bytes));
  } on ImportFailure catch (failure) {
    return _Extraction.failure(failure.reason.index);
  } catch (_) {
    return _Extraction.failure(ImportFailureReason.corrupted.index);
  }
}

ParsedCv _classifyForImport(ExtractedDocument document) =>
    parseCvText(document);

class _ImportProgressDialog extends StatelessWidget {
  const _ImportProgressDialog({required this.stage, required this.onCancel});

  final ValueListenable<int> stage;
  final VoidCallback onCancel;

  static const _keys = [
    'importStageReading',
    'importStageExtracting',
    'importStageIdentifying',
    'importStageOrganizing',
    'importStagePreparing',
  ];

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      content: ValueListenableBuilder<int>(
        valueListenable: stage,
        builder: (context, value, _) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const LinearProgressIndicator(),
            const SizedBox(height: 16),
            Text(context.tr(_keys[value.clamp(0, _keys.length - 1)])),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: onCancel,
          child: Text(context.tr('importCancel')),
        ),
      ],
    );
  }
}

String _warningKey(ImportWarning warning) => switch (warning) {
  ImportWarning.undecodableText => 'importWarningUndecodable',
  ImportWarning.columnsReadInOrder => 'importWarningColumns',
  ImportWarning.arabicGlyphsRecovered => 'importWarningArabic',
  ImportWarning.textTruncated => 'importWarningTruncated',
};
